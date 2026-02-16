#
# Cookbook:: elastic_stack_monitoring
# Recipe:: install_logstash
#
# Copyright:: 2025, All Rights Reserved.

configure_ssl = node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true'
domain = node['metadata']['elastic_stack_monitoring']['domain']
unique_id = node['metadata']['elastic_stack_monitoring']['unique_id']
node_id = node['metadata']['elastic_stack_monitoring']['node_id']

# Install Logstash
package 'logstash' do
  action :install
end

# Wait for Elasticsearch to be ready on this node
ruby_block 'wait_for_local_elasticsearch' do
  block do
    require 'net/http'
    require 'uri'
    require 'openssl'

    protocol = configure_ssl ? 'https' : 'http'
    port = node['elastic_stack_monitoring']['port']
    uri = URI.parse("#{protocol}://#{node['ipaddress']}:#{port}")
    http = Net::HTTP.new(uri.host, uri.port)
    
    if configure_ssl
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_NONE
    end

    30.times do |attempt|
      begin
        response = http.get('/')
        if [200, 401].include?(response.code.to_i)
          Chef::Log.info("Local Elasticsearch is ready for Logstash configuration after #{attempt + 1} attempts.")
          break
        end
      rescue => e
        Chef::Log.debug("Waiting for local Elasticsearch: #{e.message}")
      end
      sleep 15
    end
  end
end

# Wait for Elasticsearch passwords to be set
# Retrieve logstash password from node 1
ruby_block 'retrieve_logstash_password' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    tries = 0
    password_retrieved = false
    
    until password_retrieved || tries >= 60
      Chef::Log.info "Waiting for logstash_internal password to be generated..."
      sleep 10
      tries += 1
      
      result = query.search(:node, "metadata_elastic_stack_monitoring_unique_id:#{unique_id} AND metadata_elastic_stack_monitoring_node_id:1")
      leader = result.first.first rescue nil
      
      if leader && leader['elastic_stack_monitoring'] && leader['elastic_stack_monitoring']['logstash_password']
        node.run_state['logstash_password'] = leader['elastic_stack_monitoring']['logstash_password']
        password_retrieved = true
        Chef::Log.info "Retrieved logstash_internal password from node 1"
      end
    end
    
    raise 'Failed to retrieve logstash password from node 1' unless password_retrieved
  end
end

# Copy SSL certificates for Logstash if SSL is enabled
if configure_ssl
  directory '/etc/logstash/certs' do
    owner 'logstash'
    group 'logstash'
    mode '0700'
    action :create
  end

  bash 'copy elasticsearch certs for logstash' do
    code <<-EOH
      cp #{node['elastic_stack_monitoring']['certs_dir']}/elastic-stack-ca.crt /etc/logstash/certs/
      cp #{node['elastic_stack_monitoring']['certs_dir']}/elastic-stack.fullchain.crt /etc/logstash/certs/
      cp #{node['elastic_stack_monitoring']['certs_dir']}/elastic-stack.key /etc/logstash/certs/
      cp #{node['elastic_stack_monitoring']['certs_dir']}/beats-logstash-fullchain.crt /etc/logstash/certs/
      cp #{node['elastic_stack_monitoring']['certs_dir']}/beats-logstash.key /etc/logstash/certs/
      chown -R logstash:logstash /etc/logstash/certs
      chmod 600 /etc/logstash/certs/*.key
      chmod 644 /etc/logstash/certs/*.crt
    EOH
  end
end

# Build Elasticsearch hosts list
ruby_block 'prepare_elasticsearch_hosts' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    
    search_result = query.search(:node, "metadata_elastic_stack_monitoring_unique_id:#{unique_id}")
    all_nodes = search_result.first
    
    elasticsearch_hosts = []
    all_nodes.each do |cluster_node|
      cluster_node_id = cluster_node['metadata']['elastic_stack_monitoring']['node_id']
      if cluster_node_id.to_i <= 2
        protocol = configure_ssl ? 'https' : 'http'
        elasticsearch_hosts << "#{protocol}://es#{cluster_node_id}.#{domain}:9200"
      end
    end
    
    node.run_state['elasticsearch_hosts'] = elasticsearch_hosts.sort
    Chef::Log.info("Logstash will connect to Elasticsearch hosts: #{elasticsearch_hosts.join(', ')}")
  end
end

# Create Logstash config directory
directory '/etc/logstash/conf.d' do
  owner 'logstash'
  group 'logstash'
  mode '0755'
  action :create
end

# Configure Logstash pipeline - inputs
template '/etc/logstash/conf.d/01-inputs.conf' do
  source 'logstash-conf.d/01-inputs.conf.erb'
  owner 'logstash'
  group 'logstash'
  mode '0644'
  variables(
    configure_ssl: configure_ssl
  )
  notifies :restart, 'service[logstash]', :delayed
end

# Configure Logstash pipeline - filters
template '/etc/logstash/conf.d/02-filters.conf' do
  source 'logstash-conf.d/02-filters.conf.erb'
  owner 'logstash'
  group 'logstash'
  mode '0644'
  notifies :restart, 'service[logstash]', :delayed
end

# Configure Logstash pipeline - outputs
template '/etc/logstash/conf.d/03-outputs.conf' do
  source 'logstash-conf.d/03-outputs.conf.erb'
  owner 'logstash'
  group 'logstash'
  mode '0644'
  variables(
    elasticsearch_hosts: lazy { node.run_state['elasticsearch_hosts'] },
    configure_ssl: configure_ssl,
    ca_cert_path: configure_ssl ? '/etc/logstash/certs/elastic-stack-ca.crt' : nil,
    logstash_user: 'logstash_internal',
    logstash_password: lazy { node.run_state['logstash_password'] }
  )
  notifies :restart, 'service[logstash]', :delayed
end

service 'logstash' do
  action [:enable, :start]
end

# Open firewall port for Logstash on RHEL
if node['platform_family'] == 'rhel'
  execute 'Open Logstash port in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=5044/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end

  execute 'Add SELinux port exception for Logstash' do
    command 'semanage port -a -t http_port_t -p tcp 5044 || semanage port -m -t http_port_t -p tcp 5044'
    action :run
    only_if { `getenforce`.chomp != 'Disabled' }
  end
end

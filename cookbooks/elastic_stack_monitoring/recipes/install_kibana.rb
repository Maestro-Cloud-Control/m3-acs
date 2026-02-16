configure_ssl = node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true'
domain = node['metadata']['elastic_stack_monitoring']['domain']
unique_id = node['metadata']['elastic_stack_monitoring']['unique_id']

# Remove previous elastic_stack_monitoring entries from /etc/hosts
execute 'Remove domain entries from hosts' do
  command "sed -i '/\\.#{domain}$/d' /etc/hosts"
  action :run
end

ruby_block 'Wait for all Elastic stack cluster nodes' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    tries = 0
    all_nodes = []
    until all_nodes.size >= 3 || tries >= 60  # Wait for at least 3 nodes (2 ES + 1 Kibana)
      search_result = query.search(:node, "metadata_elastic_stack_monitoring_unique_id:#{unique_id} OR metadata_elastic_stack_monitoring_unique_id:#{unique_id}")
      all_nodes = search_result.first
      Chef::Log.info("Waiting for all Elastic nodes... found #{all_nodes.size}/3")
      sleep 10
      tries += 1
    end

    # Build hosts entries
    hosts_entries = []
    elasticsearch_urls = []
    all_nodes.each do |cluster_node|
      cluster_node_id = cluster_node['metadata']['elastic_stack_monitoring']['node_id']
      node_ip = cluster_node['ipaddress']
      if cluster_node_id.to_i <= 2
        hosts_entries << "#{node_ip} es#{cluster_node_id}.#{domain}"
        protocol = configure_ssl ? 'https' : 'http'
        elasticsearch_urls << "#{protocol}://es#{cluster_node_id}.#{domain}:9200"
      elsif cluster_node_id.to_i == 3
        hosts_entries << "#{node_ip} kibana.#{domain}"
      end
    end
    node.run_state['hosts_entries'] = hosts_entries.join("\n")
    node.run_state['elasticsearch_urls'] = elasticsearch_urls
  end
end

# Update /etc/hosts with cluster nodes
execute 'Add Elastic cluster hosts entries' do
  command lazy { "echo '#{node.run_state['hosts_entries']}' >> /etc/hosts" }
end

# Install Kibana
package 'kibana' do
  action :install
end

# SSL configuration if enabled
if configure_ssl
  # Create Kibana certs directory (after kibana package is installed)
  directory node['elastic_stack_monitoring']['kibana_certs_dir'] do 
    owner 'root'  # Use root initially, will change ownership later
    group 'root'
    mode '0755'
    action :create
    recursive true
  end

  # Fetch certificates from ES leader node
  ruby_block 'fetch elasticsearch certs from leader for kibana' do
    block do
      require 'chef/search/query'
      query = Chef::Search::Query.new
      tries = 0
      certs_node = nil
      until certs_node || tries >= 30
        Chef::Log.info "Waiting for certificates to be ready..."
        sleep 10
        tries += 1
        result = query.search(:node, "metadata_elastic_stack_monitoring_unique_id:#{unique_id} AND metadata_elastic_stack_monitoring_node_id:1")
        leader = result.first.first
        if leader && leader['shared'] && leader['shared']['certs_ready'] == 'true'
          certs_node = leader
        end
      end
      raise 'Could not fetch certificates from leader' unless certs_node
      node.run_state['certs_node'] = certs_node
      Chef::Log.info "Certificates are ready for Kibana"
    end
  end

  file "#{node['elastic_stack_monitoring']['kibana_certs_dir']}/elastic-stack-ca.crt" do
    content lazy { node.run_state['certs_node']['shared']['ca'] }
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end

  file "#{node['elastic_stack_monitoring']['kibana_certs_dir']}/elastic-stack.fullchain.crt" do
    content lazy { node.run_state['certs_node']['shared']['fullchain'] }
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end

  file "#{node['elastic_stack_monitoring']['kibana_certs_dir']}/elastic-stack.key" do
    content lazy { node.run_state['certs_node']['shared']['private_key'] }
    owner 'root'
    group 'root'
    mode '0600'
    action :create
  end

  # Set proper ownership for Kibana certificates after kibana service is installed
  bash 'Set kibana certs ownership' do
    user 'root'
    code <<-EOH
      # Ensure kibana user exists (should be created by package installation)
      if id -u kibana >/dev/null 2>&1; then
        chown -R kibana:kibana #{node['elastic_stack_monitoring']['kibana_certs_dir']}
        chmod 700 #{node['elastic_stack_monitoring']['kibana_certs_dir']}
        chmod 600 #{node['elastic_stack_monitoring']['kibana_certs_dir']}/*.key
        chmod 644 #{node['elastic_stack_monitoring']['kibana_certs_dir']}/*.crt
      else
        echo "Warning: kibana user not found, keeping root ownership"
      fi
    EOH
  end
end

port = configure_ssl ? 443 : 80
# Configure Kibana to connect to Elasticsearch
template '/etc/kibana/kibana.yml' do
  source 'kibana.yml.erb'
  owner 'root'
  group 'root'
  mode '0644'
  sensitive true
  variables(
    port: port,
    elasticsearch_hosts: lazy { node.run_state['elasticsearch_urls'] },
    configure_ssl: configure_ssl,
    ca_cert_path: configure_ssl ? "#{node['elastic_stack_monitoring']['kibana_certs_dir']}/elastic-stack-ca.crt" : nil,
    server_ssl_enabled: configure_ssl,
    server_ssl_certificate: configure_ssl ? "#{node['elastic_stack_monitoring']['kibana_certs_dir']}/elastic-stack.fullchain.crt" : nil,
    server_ssl_key: configure_ssl ? "#{node['elastic_stack_monitoring']['kibana_certs_dir']}/elastic-stack.key" : nil,
    kibana_username: 'kibana_admin',
    kibana_admin_password: node['metadata']['elastic_stack_monitoring']['kibana_admin_password']
  )
  notifies :restart, 'service[kibana]', :immediately
end

service 'kibana' do
  action [:enable, :start]
end

# Set capabilities for Kibana to bind to privileged ports
execute 'Set capabilities for Kibana to bind to privileged ports' do
  command <<-EOF
  setcap cap_net_bind_service=+ep /usr/share/kibana/bin/kibana
  setcap cap_net_bind_service=+ep /usr/share/kibana/node/bin/node
  EOF
  action :run
  not_if 'getcap /usr/share/kibana/node/bin/node | grep -q cap_net_bind_service'
end

# Open firewall port for Kibana on RHEL
if node['platform_family'] == 'rhel'
  execute 'Open Kibana port in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=#{port}/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end

  execute 'Add SELinux port exception for Kibana' do
    command "semanage port -a -t http_port_t -p tcp #{port} || semanage port -m -t http_port_t -p tcp #{port}"
    action :run
    only_if { `getenforce`.chomp != 'Disabled' }
  end
end

# Wait for Kibana to be ready
ruby_block 'wait_for_kibana' do
  block do
    require 'net/http'
    require 'uri'
    require 'json'
    require 'openssl'

    protocol = configure_ssl ? 'https' : 'http'
    uri = URI.parse("#{protocol}://localhost:#{port}/api/status")
    
    30.times do |attempt|
      begin
        http = Net::HTTP.new(uri.host, uri.port)
        if configure_ssl
          http.use_ssl = true
          http.verify_mode = OpenSSL::SSL::VERIFY_NONE
        end
        
        request = Net::HTTP::Get.new(uri.path)
        request.basic_auth('kibana_admin', node['metadata']['elastic_stack_monitoring']['kibana_admin_password'])
        response = http.request(request)
        
        if response.code.to_i == 200
          Chef::Log.info("Kibana is ready after #{attempt + 1} attempts")
          break
        end
      rescue => e
        Chef::Log.debug("Kibana not ready yet: #{e.message}")
      end
      sleep 10
    end
  end
end

# Import dashboards from files/dashboards
Dir.glob("#{Chef::Config[:file_cache_path]}/cookbooks/elastic_stack_monitoring/files/dashboards/*.ndjson").each do |dashboard_file|
  dashboard_name = File.basename(dashboard_file, '.ndjson')
  
  cookbook_file "/tmp/#{dashboard_name}.ndjson" do
    source "dashboards/#{dashboard_name}.ndjson"
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end
  
  execute "import_dashboard_#{dashboard_name}" do
    command <<-EOH
      curl -X POST "#{configure_ssl ? 'https' : 'http'}://localhost:#{port}/api/saved_objects/_import?overwrite=true" \
        -H "kbn-xsrf: true" \
        -u "kibana_admin:#{node['metadata']['elastic_stack_monitoring']['kibana_admin_password']}" \
        #{configure_ssl ? '-k' : ''} \
        --form file=@/tmp/#{dashboard_name}.ndjson
    EOH
    sensitive true
    not_if { ::File.exist?("/var/lib/kibana/.dashboard_#{dashboard_name}_imported") }
    notifies :create, "file[/var/lib/kibana/.dashboard_#{dashboard_name}_imported]", :immediately
  end
  
  file "/var/lib/kibana/.dashboard_#{dashboard_name}_imported" do
    content "Imported at #{Time.now}"
    owner 'kibana'
    group 'kibana'
    mode '0644'
    action :nothing
  end
end


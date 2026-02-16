#
# Cookbook:: apm_server
# Recipe:: install_apm_server
#
# Copyright:: 2025, All Rights Reserved.

# Install APM Server package
package 'apm-server' do
  version node['apm_server']['version']
  action :install
end

# Create SSL directory
directory node['apm_server']['ssl_dir'] do
  owner node['apm_server']['user']
  group node['apm_server']['group']
  mode '0750'
  recursive true
  action :create
end

# Generate SSL certificates if SSL is enabled
if node['metadata']['apm_server']['configure_ssl'] == 'true'
  apm_server_certs node['apm_server']['ssl_dir'] do
    domain node['metadata']['apm_server']['domain']
    server_common_name "apms.#{node['metadata']['apm_server']['domain']}"
    client_common_name 'APM Client'
    owner node['apm_server']['user']
    group node['apm_server']['group']
    action :create
  end
end

# Determine output configuration based on whether connecting to existing elastic stack
configure_existing_elastic = node['metadata']['apm_server']['configure_existing_elastic_stack'] == 'true'
monitoring_server_name = node['metadata']['apm_server']['monitoring_server']

if configure_existing_elastic
  # Retrieve Logstash and Beats credentials from monitoring server
  ruby_block 'fetch_beats_logstash_config' do
    block do
      require 'chef/search/query'
      query = Chef::Search::Query.new
      tries = 0
      monitoring_node = nil
      
      until monitoring_node || tries >= 30
        Chef::Log.info "Searching for monitoring server: #{monitoring_server_name}..."
        sleep 10
        tries += 1
        
        result = query.search(:node, "monitoring_logstash_server_name:#{monitoring_server_name}")
        all_nodes = result.first rescue []
        
        all_nodes.each do |node_candidate|
          if node_candidate['monitoring'] && node_candidate['monitoring']['logstash']
            monitoring_node = node_candidate
            Chef::Log.info "Found monitoring server with Logstash configuration"
            break
          end
        end
        
        break if monitoring_node
      end
      
      raise "Could not fetch Logstash configuration from monitoring server: #{monitoring_server_name}" unless monitoring_node
      
      # Store configuration in node run state
      node.run_state['monitoring_ca'] = monitoring_node['monitoring']['logstash']['ca']
      node.run_state['logstash_hosts'] = monitoring_node['monitoring']['logstash']['hosts']
      node.run_state['beats_password'] = monitoring_node['monitoring']['logstash']['beats_writer_password']
      node.run_state['hosts_entry'] = monitoring_node['monitoring']['logstash']['hosts_entry']
      
      Chef::Log.info("Retrieved Logstash hosts: #{node.run_state['logstash_hosts'].join(', ')}")
    end
  end

  # Add hosts entry if provided
  execute 'add_hosts_entry' do
    command lazy { "echo '# APM Logstash hosts:\n#{node.run_state['hosts_entry']}' >> /etc/hosts" }
    only_if { node.run_state['hosts_entry'] && !node.run_state['hosts_entry'].empty? }
    not_if "grep -q 'APM Logstash' /etc/hosts"
  end

  # Copy SSL CA certificate for APM Server
  directory "#{node['apm_server']['config_dir']}/certs" do
    owner node['apm_server']['user']
    group node['apm_server']['group']
    mode '0755'
    action :create
  end

  file "#{node['apm_server']['config_dir']}/certs/ca.crt" do
    content lazy { node.run_state['monitoring_ca'] }
    owner node['apm_server']['user']
    group node['apm_server']['group']
    mode '0644'
    action :create
  end
end

# Configure APM Server
template "#{node['apm_server']['config_dir']}/apm-server.yml" do
  source 'apm-server.yml.erb'
  owner node['apm_server']['user']
  group node['apm_server']['group']
  mode '0600'
  sensitive true
  variables(
    host: node['apm_server']['host'],
    max_connections: node['apm_server']['max_connections'],
    max_event_size: node['apm_server']['max_event_size'],
    idle_timeout: node['apm_server']['idle_timeout'],
    read_timeout: node['apm_server']['read_timeout'],
    shutdown_timeout: node['apm_server']['shutdown_timeout'],
    write_timeout: node['apm_server']['write_timeout'],
    queue_mem_events: node['apm_server']['queue_mem_events'],
    queue_mem_flush_min_events: node['apm_server']['queue_mem_flush_min_events'],
    queue_mem_flush_timeout: node['apm_server']['queue_mem_flush_timeout'],
    data_dir: node['apm_server']['data_dir'],
    log_level: node['apm_server']['log_level'],
    ssl_enabled: node['metadata']['apm_server']['configure_ssl'] == 'true',
    ssl_certificate: "#{node['apm_server']['ssl_dir']}/server.crt",
    ssl_key: "#{node['apm_server']['ssl_dir']}/server.key",
    configure_existing_elastic: configure_existing_elastic,
    logstash_hosts: lazy { node.run_state['logstash_hosts'] || [] },
    beats_user: 'beats_writer',
    beats_password: lazy { node.run_state['beats_password'] || '' },
    output_ssl_enabled: configure_existing_elastic,
    ca_cert_path: configure_existing_elastic ? "#{node['apm_server']['config_dir']}/certs/ca.crt" : nil
  )
  notifies :restart, 'service[apm-server]', :delayed
end

# Configure firewall
case node['platform_family']
when 'debian'
  execute 'allow_apm_server_port' do
    command "ufw allow #{node['apm_server']['port']}/tcp"
    not_if "ufw status | grep -q '#{node['apm_server']['port']}/tcp'"
    only_if 'which ufw'
  end

when 'rhel'
  execute 'allow_apm_server_port_firewalld' do
    command "firewall-cmd --permanent --add-port=#{node['apm_server']['port']}/tcp && firewall-cmd --reload"
    not_if "firewall-cmd --list-ports | grep -q '#{node['apm_server']['port']}/tcp'"
    only_if 'which firewall-cmd'
  end
end

# Enable and start APM Server service
service 'apm-server' do
  action [:enable, :start]
end


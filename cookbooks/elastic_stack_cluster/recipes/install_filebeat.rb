#
# Cookbook:: elastic_stack_cluster
# Recipe:: install_filebeat
#
# Copyright:: 2025, All Rights Reserved.

# UPDATED: This recipe now connects directly to Elasticsearch (Logstash disabled)
# Configuration
monitoring_server_name = node['monitoring']['server_name']
service_agent_name = node['monitoring']['service_agent_name']
service_agent_name = node['hostname'] if service_agent_name.nil? || service_agent_name.empty?
configure_ssl = node['monitoring']['ssl_enabled'] != false

Chef::Log.info "Filebeat service_agent_name: #{service_agent_name}"
Chef::Log.info "Filebeat will connect directly to Elasticsearch"

raise 'node[\'monitoring\'][\'server_name\'] must be set' if monitoring_server_name.nil? || monitoring_server_name.empty?

# Install Filebeat
package 'filebeat' do
  version node['elastic_stack_cluster']['components_version']
  action :install
end

# Retrieve Beats credentials and Elasticsearch connection info
ruby_block 'fetch_beats_elasticsearch_config' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    tries = 0
    monitoring_node = nil
    
    until monitoring_node || tries >= 30
      Chef::Log.info "Searching for monitoring server: #{monitoring_server_name}..."
      sleep 10
      tries += 1
      
      result = query.search(:node, "monitoring_server_name:#{monitoring_server_name} AND metadata_elastic_stack_cluster_is_first_node:true")
      all_nodes = result.first rescue []
      
      all_nodes.each do |node_candidate|
        if node_candidate['monitoring']
          monitoring_node = node_candidate
          Chef::Log.info "Found monitoring server"
          break
        end
      end
      
      break if monitoring_node
    end
    
    raise "Could not fetch Beats data from monitoring server: #{monitoring_server_name}" unless monitoring_node
    
    # Get Elasticsearch connection info
    domain = monitoring_node['metadata']['elastic_stack_cluster']['domain']
    configure_ssl_remote = monitoring_node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true'
    
    es_hosts = []
    (1..3).each do |i|
      protocol = configure_ssl_remote ? 'https' : 'http'
      es_hosts << "#{protocol}://es#{i}.#{domain}:9200"
    end
    
    node.run_state['elasticsearch_hosts'] = es_hosts
    node.run_state['beats_password'] = monitoring_node['elastic_stack_cluster']['beats_password']
    
    # Get CA certificate if SSL is enabled
    if configure_ssl_remote && monitoring_node['shared'] && monitoring_node['shared']['ca']
      node.run_state['monitoring_ca'] = monitoring_node['shared']['ca']
    end
    
    # Build hosts entry
    hosts_entries = []
    (1..3).each do |i|
      # Need to search for actual IPs
      es_node_result = query.search(:node, "metadata_elastic_stack_cluster_unique_id:#{monitoring_node['metadata']['elastic_stack_cluster']['unique_id']} AND metadata_elastic_stack_cluster_node_number:#{i}")
      es_node = es_node_result.first.first rescue nil
      if es_node
        hosts_entries << "#{es_node['ipaddress']} es#{i}.#{domain}"
      end
    end
    node.run_state['hosts_entry'] = hosts_entries.join("\n")
  end
end

# Add hosts entry if provided
execute 'add_hosts_entry' do
  command lazy { "echo '# Beats hosts:\n#{node.run_state['hosts_entry']}' >> /etc/hosts" }
  only_if { node.run_state['hosts_entry'] && !node.run_state['hosts_entry'].empty? }
  not_if "grep -q 'Beats' /etc/hosts"
end

# Copy SSL CA certificate for Filebeat if SSL is enabled
if configure_ssl
  directory '/etc/filebeat/certs' do
    owner 'root'
    group 'root'
    mode '0755'
    action :create
  end

  file '/etc/filebeat/certs/ca.crt' do
    content lazy { node.run_state['monitoring_ca'] }
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end
end

# Configure Filebeat
template '/etc/filebeat/filebeat.yml' do
  source 'filebeat.yml.erb'
  owner 'root'
  group 'root'
  mode '0600'
  sensitive true
  variables(
    # Connect directly to Elasticsearch
    elasticsearch_hosts: lazy { node.run_state['elasticsearch_hosts'] },
    configure_ssl: configure_ssl,
    ca_cert_path: configure_ssl ? '/etc/filebeat/certs/ca.crt' : nil,
    beats_user: 'beats_writer',
    beats_password: lazy { node.run_state['beats_password'] },
    beat_name: "#{service_agent_name}-#{node['ipaddress']}",
    service_agent_name: service_agent_name
  )
  notifies :restart, 'service[filebeat]', :delayed
end

# Create inputs directory
directory '/etc/filebeat/inputs.d' do
  owner 'root'
  group 'root'
  mode '0755'
  action :create
end

# Configure journald input - capture everything
template '/etc/filebeat/inputs.d/journald.yml' do
  source 'inputs/filebeat/journald.yml.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    seek: 'tail',
    id: 'everything'
  )
  notifies :restart, 'service[filebeat]', :delayed
end

# Enable system module
execute 'enable filebeat system module' do
  command 'filebeat modules enable system'
  not_if "filebeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w system"
end

# Configure system module
template '/etc/filebeat/modules.d/system.yml' do
  source 'modules/filebeat/system.yml.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    syslog_enabled: true,
    syslog_paths: ['/var/log/syslog', '/var/log/messages'],
    auth_enabled: true,
    auth_paths: ['/var/log/auth.log', '/var/log/secure']
  )
  notifies :restart, 'service[filebeat]', :delayed
end

# Enable elasticsearch module (optional - controlled by attribute)
if node['monitoring']['enable_elasticsearch_module']
  execute 'enable filebeat elasticsearch module' do
    command 'filebeat modules enable elasticsearch'
    not_if "filebeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w elasticsearch"
  end
end

# Enable kibana module (optional - controlled by attribute)
if node['monitoring']['enable_kibana_module']
  execute 'enable filebeat kibana module' do
    command 'filebeat modules enable kibana'
    not_if "filebeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w kibana"
  end
end

# Enable logstash module (optional - controlled by attribute)
if node['monitoring']['enable_logstash_module']
  execute 'enable filebeat logstash module' do
    command 'filebeat modules enable logstash'
    not_if "filebeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w logstash"
  end
end

service 'filebeat' do
  action [:enable, :start]
end


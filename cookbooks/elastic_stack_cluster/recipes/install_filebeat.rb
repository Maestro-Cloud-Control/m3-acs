#
# Cookbook:: elastic_stack_cluster
# Recipe:: install_filebeat
#
# Copyright:: 2025, All Rights Reserved.

# Configuration - support both self-monitoring and external monitoring
configure_ssl = true
monitoring_server_name = node['monitoring']['server_name']
service_agent_name = node['monitoring']['service_agent_name']
service_agent_name = node['hostname'] if service_agent_name.nil? || service_agent_name.empty?
hostname = node['monitoring']['hostname']
hostname = service_agent_name if hostname.nil? || hostname.empty?

# Check if this is self-monitoring (part of elastic_stack_cluster)
is_cluster_node = node['metadata']['elastic_stack_cluster'] && node['metadata']['elastic_stack_cluster']['unique_id']
Chef::Log.info "Filebeat service_agent_name: #{service_agent_name}"
Chef::Log.info "Filebeat mode: #{is_cluster_node ? 'self-monitoring' : 'external monitoring'}"
raise 'node[\'monitoring\'][\'server_name\'] must be set' if monitoring_server_name.nil? || monitoring_server_name.empty?

# External monitoring - fetch from remote monitoring server
ruby_block 'fetch_beats_elasticsearch_config' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    tries = 0
    monitoring_node = nil
    
    until monitoring_node || tries >= 30
      Chef::Log.info "Searching for monitoring server: #{monitoring_server_name}..."
      tries += 1
      
      result = query.search(:node, "monitoring_server_name:#{monitoring_server_name} AND monitoring_server_configured:true")
      all_nodes = result.first rescue []
      
      all_nodes.each do |node_candidate|
        if node_candidate['monitoring']
          monitoring_node = node_candidate['monitoring']
          Chef::Log.info "Found monitoring server"
          break
        end
      end

      break if monitoring_node
      sleep 5
    end
    
    raise "Could not fetch Beats data from monitoring server: #{monitoring_server_name}" unless monitoring_node

    node.run_state['connection_hosts'] = monitoring_node['connection_hosts']
    node.run_state['hosts_entry'] = monitoring_node['hosts_entry']
    node.run_state['beats_password'] = monitoring_node['beats_password']
    node.run_state['ca_content'] = monitoring_node['ca_content']

    Chef::Log.info "Successfully fetched Beats configuration from monitoring server: #{monitoring_server_name}"

    hosts_file = '/etc/hosts'
    marker_begin = "# BEGIN MONITORING_SERVER_DATA"
    marker_end = "# END MONITORING_SERVER_DATA"
    hosts_content = ::File.read(hosts_file)
    hosts_content.gsub!(/#{Regexp.escape(marker_begin)}.*?#{Regexp.escape(marker_end)}\n?/m, '')
    hosts_content = hosts_content.rstrip + "\n" + marker_begin + "\n" + monitoring_node['hosts_entry'] + "\n" + marker_end + "\n"
    ::File.write(hosts_file, hosts_content)

    Chef::Log.info("Updated /etc/hosts with monitoring server entry")
  end
end

package 'filebeat' do
  version node['elastic_stack_cluster']['components_version']
  action :install
end

directory '/etc/filebeat/certs' do
  owner 'root'
  group 'root'
  mode '0755'
  action :create
end

file '/etc/filebeat/certs/ca.crt' do
  content lazy { node.run_state['ca_content'] }
  owner 'root'
  group 'root'
  mode '0644'
  action :create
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
    elasticsearch_hosts: lazy { node.run_state['connection_hosts'] },
    configure_ssl: configure_ssl,
    ca_cert_path: configure_ssl ? '/etc/filebeat/certs/ca.crt' : nil,
    beats_user: 'beats_writer',
    beats_password: lazy { node.run_state['beats_password'] },
    beat_name: "#{hostname}-#{node['ipaddress']}",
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


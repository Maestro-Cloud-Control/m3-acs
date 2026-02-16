#
# Cookbook:: elastic_stack_monitoring
# Recipe:: install_auditbeat
#
# Copyright:: 2025, All Rights Reserved.

# Simple configuration - always use node['monitoring'] attributes
monitoring_server_name = node['monitoring']['server_name']
service_agent_name = node['monitoring']['service_agent_name']
service_agent_name = node['hostname'] if service_agent_name.nil? || service_agent_name.empty?
configure_ssl = node['monitoring']['ssl_enabled'] != false  # Default to true

Chef::Log.info "Auditbeat service_agent_name: #{service_agent_name}"

raise 'node[\'monitoring\'][\'server_name\'] must be set' if monitoring_server_name.nil? || monitoring_server_name.empty?

# Install Auditbeat
package 'auditbeat' do
  action :install
end

# Retrieve Beats creds
ruby_block 'fetch_beats_logstash_ca' do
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
          Chef::Log.info "Found monitoring server"
          break
        end
      end
      
      break if monitoring_node
    end
    
    raise "Could not fetch Beats-Logstash data from monitoring server: #{monitoring_server_name}" unless monitoring_node
    
    node.run_state['monitoring_ca'] = monitoring_node['monitoring']['logstash']['ca']
    node.run_state['logstash_hosts_from_monitoring'] = monitoring_node['monitoring']['logstash']['hosts']
    node.run_state['beats_password'] = monitoring_node['monitoring']['logstash']['beats_writer_password']
    node.run_state['hosts_entry'] = monitoring_node['monitoring']['logstash']['hosts_entry']
  end
end

# Add hosts entry if provided
execute 'add_hosts_entry' do
  command lazy { "echo '# Beats hosts:\n#{node.run_state['hosts_entry']}' >> /etc/hosts" }
  only_if { node.run_state['hosts_entry'] && !node.run_state['hosts_entry'].empty? }
  not_if "grep -q 'Beats' /etc/hosts"
end

# Copy SSL CA certificate for Auditbeat if SSL is enabled
if configure_ssl
  directory '/etc/auditbeat/certs' do
    owner 'root'
    group 'root'
    mode '0755'
    action :create
  end

  file '/etc/auditbeat/certs/ca.crt' do
    content lazy { node.run_state['monitoring_ca'] }
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end
end

# Configure Auditbeat
template '/etc/auditbeat/auditbeat.yml' do
  source 'auditbeat.yml.erb'
  owner 'root'
  group 'root'
  mode '0600'
  sensitive true
  variables(
    logstash_hosts: lazy { node.run_state['logstash_hosts_from_monitoring'] },
    configure_ssl: configure_ssl,
    ca_cert_path: configure_ssl ? '/etc/auditbeat/certs/ca.crt' : nil,
    beats_user: 'beats_writer',
    beats_password: lazy { node.run_state['beats_password'] },
    beat_name: "#{service_agent_name}-#{node['ipaddress']}",
    service_agent_name: service_agent_name,
    tags: []
  )
  notifies :restart, 'service[auditbeat]', :delayed
end

service 'auditbeat' do
  action [:enable, :start]
end

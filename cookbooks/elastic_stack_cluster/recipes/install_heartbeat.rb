#
# Cookbook:: elastic_stack_cluster
# Recipe:: install_heartbeat
#
# Copyright:: 2025, All Rights Reserved.

# UPDATED: This recipe now connects directly to Elasticsearch (Logstash disabled)
# This recipe can be included by external services for monitoring

monitoring_server_name = node['monitoring']['server_name'] rescue nil
service_agent_name = node['monitoring']['service_agent_name'] rescue nil
service_agent_name = node['hostname'] if service_agent_name.nil? || service_agent_name.empty?
configure_ssl = node['monitoring']['ssl_enabled'] != false rescue true

raise 'node[\'monitoring\'][\'server_name\'] must be set' if monitoring_server_name.nil? || monitoring_server_name.empty?

Chef::Log.info "Heartbeat service_agent_name: #{service_agent_name}"
Chef::Log.info "Heartbeat will connect to monitoring server: #{monitoring_server_name}"
Chef::Log.info "Heartbeat will connect directly to Elasticsearch"

# Install Heartbeat
package 'heartbeat-elastic' do
  version node['elastic_stack_cluster']['components_version']
  action :install
end

# Fetch monitoring server configuration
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

# Copy SSL CA certificate for Heartbeat if SSL is enabled
if configure_ssl
  directory '/etc/heartbeat/certs' do
    owner 'root'
    group 'root'
    mode '0755'
    action :create
  end

  file '/etc/heartbeat/certs/ca.crt' do
    content lazy { node.run_state['monitoring_ca'] }
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end
end

# Create directory for heartbeat monitors
directory '/etc/heartbeat/monitors.d' do
  owner 'root'
  group 'root'
  mode '0755'
  action :create
end

# Configure Heartbeat
template '/etc/heartbeat/heartbeat.yml' do
  source 'heartbeat.yml.erb'
  owner 'root'
  group 'root'
  mode '0600'
  sensitive true
  variables(
    # Connect directly to Elasticsearch
    elasticsearch_hosts: lazy { node.run_state['elasticsearch_hosts'] },
    configure_ssl: configure_ssl,
    ca_cert_path: configure_ssl ? '/etc/heartbeat/certs/ca.crt' : nil,
    beats_user: 'beats_writer',
    beats_password: lazy { node.run_state['beats_password'] },
    beat_name: "#{service_agent_name}-#{node['ipaddress']}",
    service_agent_name: service_agent_name,
    tags: []
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end

service 'heartbeat-elastic' do
  action [:enable, :start]
end

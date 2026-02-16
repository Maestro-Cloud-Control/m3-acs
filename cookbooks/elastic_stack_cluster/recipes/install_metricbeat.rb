#
# Cookbook:: elastic_stack_cluster
# Recipe:: install_metricbeat
#
# Copyright:: 2025, All Rights Reserved.

# Configuration - support both self-monitoring and external monitoring
monitoring_server_name = node['monitoring']['server_name']
service_agent_name = node['monitoring']['service_agent_name']
service_agent_name = node['hostname'] if service_agent_name.nil? || service_agent_name.empty?
configure_ssl = node['monitoring']['ssl_enabled'] != false

# Check if this is self-monitoring (part of elastic_stack_cluster)
is_cluster_node = node['metadata']['elastic_stack_cluster'] && node['metadata']['elastic_stack_cluster']['unique_id']
# enable_logstash = is_cluster_node ? (node['metadata']['elastic_stack_cluster']['enable_logstash'] == 'true') : false  # COMMENTED OUT - Logstash disabled

Chef::Log.info "Metricbeat service_agent_name: #{service_agent_name}"
Chef::Log.info "Metricbeat mode: #{is_cluster_node ? 'self-monitoring' : 'external monitoring'}"

raise 'node[\'monitoring\'][\'server_name\'] must be set' if monitoring_server_name.nil? || monitoring_server_name.empty?

# Install Metricbeat
package 'metricbeat' do
  version node['elastic_stack_cluster']['components_version']
  action :install
end

# COMMENTED OUT - Logstash temporarily disabled
# if is_cluster_node && enable_logstash
#   # Self-monitoring with Logstash - retrieve from local cluster
#   ruby_block 'fetch_local_logstash_config' do
#     ...
#   end
# elsif is_cluster_node && !enable_logstash

if is_cluster_node
  # Self-monitoring - direct to Elasticsearch
  Chef::Log.info "Metricbeat will send directly to local Elasticsearch"
  
  ruby_block 'fetch_beats_password' do
    block do
      require 'chef/search/query'
      query = Chef::Search::Query.new
      unique_id = node['metadata']['elastic_stack_cluster']['unique_id']
      
      first_node_result = query.search(:node, "metadata_elastic_stack_cluster_unique_id:#{unique_id} AND metadata_elastic_stack_cluster_is_first_node:true")
      first_node = first_node_result.first.first rescue nil
      
      if first_node && first_node['elastic_stack_cluster'] && first_node['elastic_stack_cluster']['beats_password']
        node.run_state['beats_password'] = first_node['elastic_stack_cluster']['beats_password']
      end
      
      # Get Elasticsearch nodes for connection
      domain = node['metadata']['elastic_stack_cluster']['domain']
      es_nodes = []
      (1..3).each do |i|
        protocol = configure_ssl ? 'https' : 'http'
        es_nodes << "#{protocol}://es#{i}.#{domain}:9200"
      end
      node.run_state['elasticsearch_hosts'] = es_nodes
      
      # Get CA certificate if SSL is enabled
      if configure_ssl
        ca_cert_path = "#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack-ca.crt"
        if ::File.exist?(ca_cert_path)
          node.run_state['ca_cert_content'] = ::File.read(ca_cert_path)
        end
      end
    end
  end
else
  # External monitoring - fetch from remote monitoring server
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
        node.run_state['ca_cert_content'] = monitoring_node['shared']['ca']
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
end

# Add hosts entry if provided
execute 'add_hosts_entry' do
  command lazy { "echo '# Beats hosts:\n#{node.run_state['hosts_entry']}' >> /etc/hosts" }
  only_if { node.run_state['hosts_entry'] && !node.run_state['hosts_entry'].empty? }
  not_if "grep -q 'Beats' /etc/hosts"
end

# Copy SSL CA certificate for Metricbeat if SSL is enabled
if configure_ssl
  directory '/etc/metricbeat/certs' do
    owner 'root'
    group 'root'
    mode '0755'
    action :create
  end

  file '/etc/metricbeat/certs/ca.crt' do
    content lazy { node.run_state['ca_cert_content'] }
    owner 'root'
    group 'root'
    mode '0644'
    action :create
    only_if { node.run_state['ca_cert_content'] }
  end
end

# Configure Metricbeat
template '/etc/metricbeat/metricbeat.yml' do
  source 'metricbeat.yml.erb'
  owner 'root'
  group 'root'
  mode '0600'
  sensitive true
  variables(
    # Connect directly to Elasticsearch
    elasticsearch_hosts: lazy { node.run_state['elasticsearch_hosts'] },
    configure_ssl: configure_ssl,
    ca_cert_path: configure_ssl ? '/etc/metricbeat/certs/ca.crt' : nil,
    beats_user: 'beats_writer',
    beats_password: lazy { node.run_state['beats_password'] },
    beat_name: "#{service_agent_name}-#{node['ipaddress']}",
    service_agent_name: service_agent_name,
    tags: is_cluster_node ? ['self-monitoring'] : []
  )
  notifies :restart, 'service[metricbeat]', :delayed
end

# Enable system module
execute 'enable metricbeat system module' do
  command 'metricbeat modules enable system'
  not_if "metricbeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w system"
end

# Configure system module
template '/etc/metricbeat/modules.d/system.yml' do
  source 'modules/metricbeat/system.yml.erb'
  owner 'root'
  group 'root'
  mode '0644'
  notifies :restart, 'service[metricbeat]', :delayed
end

# Enable elasticsearch module (optional - controlled by attribute)
if node['monitoring']['enable_elasticsearch_module']
  execute 'enable metricbeat elasticsearch module' do
    command 'metricbeat modules enable elasticsearch'
    not_if "metricbeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w elasticsearch"
  end
end

# Enable kibana module (optional - controlled by attribute)
if node['monitoring']['enable_kibana_module']
  execute 'enable metricbeat kibana module' do
    command 'metricbeat modules enable kibana'
    not_if "metricbeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w kibana"
  end
end

# Enable logstash module (optional - controlled by attribute)
if node['monitoring']['enable_logstash_module']
  execute 'enable metricbeat logstash module' do
    command 'metricbeat modules enable logstash'
    not_if "metricbeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w logstash"
  end
end

service 'metricbeat' do
  action [:enable, :start]
end

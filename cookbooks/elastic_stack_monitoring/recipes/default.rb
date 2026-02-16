#
# Cookbook Name:: elastic_stack
# Recipe:: default
#
# Copyright:: 2025, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'elastic_stack_monitoring'
  action :nothing
end.run_action(:update)

node.save

# include_recipe 'elastic_stack_monitoring::mount_add_volume'
include_recipe 'elastic_stack_monitoring::install_repos'

node_id = node['metadata']['elastic_stack_monitoring']['node_id'].to_i

# Set monitoring attributes for all nodes
node.normal['monitoring']['server_name'] = node['metadata']['elastic_stack_monitoring']['monitoring_server_name'] || 'mcc-monitoring-service'
node.normal['monitoring']['service_agent_name'] = node['metadata']['elastic_stack_monitoring']['service_agent_name'] || node['hostname']
node.normal['monitoring']['ssl_enabled'] = true

case node_id
when 1, 2
  include_recipe 'elastic_stack_monitoring::install_elasticsearch'
  include_recipe 'elastic_stack_monitoring::install_logstash'
when 3
  include_recipe 'elastic_stack_monitoring::install_kibana'
  node.normal['monitoring']['enable_kibana_module'] = true
  # include_recipe 'elastic_stack_monitoring::install_metricbeat'
  # include_recipe 'elastic_stack_monitoring::install_filebeat'
end
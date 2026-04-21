#
# Cookbook Name:: elastic_stack_cluster
# Recipe:: default
#
# Copyright:: 2025, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'elastic_stack_cluster'
  action :nothing
end.run_action(:update)

node.save

unique_id = node['metadata']['elastic_stack_cluster']['unique_id']
cluster_size = node['metadata']['elastic_stack_cluster']['cluster_size'].to_i
role_name = 'elastic_stack_cluster'

cluster_data 'wait_for_elastic_stack_cluster_nodes' do
  query "roles:#{role_name} AND metadata_elastic_stack_cluster_unique_id:#{unique_id}"
  chef_role role_name
  minimum_nodes node['metadata']['elastic_stack_cluster']['setup_haproxy'] == 'true' ? cluster_size + 1 : cluster_size
  wait_for_nodes true
  action :wait
end

cluster_data 'discover_elastic_stack_cluster_nodes' do
  query "roles:#{role_name} AND metadata_elastic_stack_cluster_unique_id:#{unique_id}"
  chef_role role_name
  output_attribute 'elastic_stack_cluster_nodes'
  update_hosts true
  action :update
end

include_recipe 'elastic_stack_cluster::install_repos'

configure_as_monitoring_service = node['metadata']['elastic_stack_cluster']['configure_as_monitoring_service'] == 'true'
enable_self_monitoring = node['metadata']['elastic_stack_cluster']['enable_self_monitoring'] == 'true'

if node['metadata']['elastic_stack_cluster']['node_id'].match?(/\A\d+\z/) 
  include_recipe 'elastic_stack_cluster::install_elasticsearch'

  if configure_as_monitoring_service
    node.normal['monitoring']['server_name'] = node['metadata']['elastic_stack_cluster']['monitoring_server_name']
    node.normal['monitoring']['service_agent_name'] = "elastic"
    node.normal['monitoring']['ssl_enabled'] = true

    if enable_self_monitoring
      include_recipe 'elastic_stack_cluster::install_metricbeat'
    end
  end
else
  include_recipe 'elastic_stack_cluster::install_kibana'
  include_recipe 'elastic_stack_cluster::ssl'
  if configure_as_monitoring_service && enable_self_monitoring
    node.normal['monitoring']['enable_kibana_module'] = true
    node.normal['monitoring']['server_name'] = node['metadata']['elastic_stack_cluster']['monitoring_server_name']
    node.normal['monitoring']['service_agent_name'] = "kibana"
    node.normal['monitoring']['ssl_enabled'] = true
    include_recipe 'elastic_stack_cluster::install_metricbeat'
  end
end
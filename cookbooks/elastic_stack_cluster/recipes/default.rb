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

# include_recipe 'elastic_stack_cluster::mount_add_volume'
include_recipe 'elastic_stack_cluster::install_repos'

# Determine node role based on node_type metadata
node_type = node['metadata']['elastic_stack_cluster']['node_type'] || 'elasticsearch'
# enable_logstash = node['metadata']['elastic_stack_cluster']['enable_logstash'] == 'true'  # COMMENTED OUT - Logstash temporarily disabled
configure_as_monitoring_service = node['metadata']['elastic_stack_cluster']['configure_as_monitoring_service'] == 'true'
enable_self_monitoring = node['metadata']['elastic_stack_cluster']['enable_self_monitoring'] == 'true'

# Set monitoring attributes if acting as monitoring service
if configure_as_monitoring_service
  node.normal['monitoring']['server_name'] = node['metadata']['elastic_stack_cluster']['monitoring_server_name'] || 'elastic-cluster-monitoring'
  node.normal['monitoring']['service_agent_name'] = "elastic"
  node.normal['monitoring']['ssl_enabled'] = true
end

case node_type
when 'elasticsearch'
  include_recipe 'elastic_stack_cluster::install_elasticsearch'

  # Install Logstash if enabled
  # COMMENTED OUT - Logstash temporarily disabled
  # if enable_logstash
  #   include_recipe 'elastic_stack_cluster::install_logstash'
  # end
  
  # Install self-monitoring (Metricbeat only) if configured as monitoring service and self-monitoring enabled
  if configure_as_monitoring_service && enable_self_monitoring
    include_recipe 'elastic_stack_cluster::install_metricbeat'
  end
  
when 'kibana'
  include_recipe 'elastic_stack_cluster::install_kibana'
  
  # Install self-monitoring (Metricbeat only) on Kibana if configured as monitoring service and self-monitoring enabled
  if configure_as_monitoring_service && enable_self_monitoring
    node.normal['monitoring']['enable_kibana_module'] = true
    include_recipe 'elastic_stack_cluster::install_metricbeat'
  end
end
#
# Cookbook:: minio
# Recipe:: default
#
# Copyright:: 2023, The Authors, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'minio_cluster'
  action :nothing
end.run_action(:update)

node.save

unique_id = node['metadata']['minio_cluster']['unique_id']
cluster_size = node['metadata']['minio_cluster']['cluster_size'].to_i
role_name = 'minio_cluster'

cluster_data 'wait_for_minio_cluster_nodes' do
  query "roles:#{role_name} AND metadata_minio_cluster_unique_id:#{unique_id}"
  chef_role role_name
  minimum_nodes node['metadata']['minio_cluster']['setup_haproxy'] == 'true' ? cluster_size + 1 : cluster_size
  wait_for_nodes true
  action :wait
end

cluster_data 'discover_minio_cluster_nodes' do
  query "roles:#{role_name} AND metadata_minio_cluster_unique_id:#{unique_id}"
  chef_role role_name
  output_attribute 'minio_cluster_nodes'
  update_hosts true
  action :update
end

if node['metadata']['minio_cluster']['node_id'].match?(/\A\d+\z/)
  if node['metadata']['minio_cluster']['configure_kes'] == 'true'
    include_recipe 'minio_cluster::install_kes'
  end
  include_recipe 'minio_cluster::install_minio'

  if node['metadata']['minio_cluster']['enable_backup'] == 'true'
    node.normal['backup']['server_name'] = node['metadata']['minio_cluster']['backup_server']
    node.normal['backup']['role'] = 'minio_cluster'
    if node['metadata']['minio_cluster']['hostname'] && node['metadata']['minio_cluster']['domain']
      node.normal['backup']['fqdn'] = "#{node['metadata']['minio_cluster']['hostname']}.#{node['metadata']['minio_cluster']['domain']}"
    else
      node.normal['backup']['fqdn'] = node['ipaddress']
    end
    include_recipe 'bareos_server::install_client'
  end

  if node['metadata']['minio_cluster']['enable_monitoring'] == 'true'
    include_recipe 'minio_cluster::configure_monitoring'
  end
else
  include_recipe 'minio_cluster::setup_haproxy'
end

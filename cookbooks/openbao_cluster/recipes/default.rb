#
# Cookbook:: openbao
# Recipe:: default
#
# Copyright:: 2023, The Authors, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'openbao_cluster'
  action :nothing
end.run_action(:update)

unique_id = node['metadata']['openbao_cluster']['unique_id']
cluster_size = node['metadata']['openbao_cluster']['cluster_size']&.to_i || 3
role_name = 'openbao_cluster'

cluster_data 'openbao Cluster data' do
  query "roles:#{role_name} AND metadata_openbao_cluster_unique_id:#{unique_id}"
  chef_role role_name
  minimum_nodes node['metadata']['openbao_cluster']['setup_haproxy'] == 'true' ? cluster_size + 1 : cluster_size
  output_attribute 'openbao_cluster_nodes'
  update_hosts true
  action [:wait, :update]
end

node.normal['shared']['cert_ready'] = 'false'
node.normal['shared']['openbao_ready'] = 'false'
node.save

if node['metadata']['openbao_cluster']['node_id'].to_s.match?(/\A\d+\z/)
  include_recipe 'openbao_cluster::install_openbao'
  include_recipe 'openbao_cluster::configure_openbao'

  if node['metadata']['openbao_cluster']['node_id'] == '1'
    include_recipe 'openbao_cluster::initialize_openbao'
  else
    include_recipe 'openbao_cluster::join_cluster'
  end

  if node['metadata']['openbao_cluster']['enable_backup'] == 'true'
    node.normal['backup']['server_name'] = node['metadata']['openbao_cluster']['backup_server']
    node.normal['backup']['role'] = 'openbao'
    if node['metadata']['openbao_cluster']['hostname'] && node['metadata']['openbao_cluster']['domain']
      node.normal['backup']['fqdn'] = "#{node['metadata']['openbao_cluster']['hostname']}.#{node['metadata']['openbao_cluster']['domain']}"
    else
      node.normal['backup']['fqdn'] = node['ipaddress']
    end
    include_recipe 'bareos_server::install_client'
  end

  if node['metadata']['openbao_cluster']['enable_monitoring'] == 'true'
    include_recipe 'openbao_cluster::configure_monitoring'
  end
else
  include_recipe 'openbao_cluster::setup_haproxy'
end

#
# Cookbook:: vault
# Recipe:: default
#
# Copyright:: 2023, The Authors, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'vault_cluster'
  action :nothing
end.run_action(:update)

cluster_data 'Vault Cluster data' do
  query "roles:vault_cluster AND metadata_vault_cluster_unique_id:#{node['metadata']['vault_cluster']['unique_id']}"
  chef_role 'vault_cluster'
  minimum_nodes 3
  update_hosts true
  action [:wait, :update]
end

node.normal['shared']['cert_ready'] = 'false'
node.normal['shared']['vault_ready'] = 'false'
node.save

include_recipe 'vault_cluster::install_vault'
include_recipe 'vault_cluster::configure_vault'

if node['metadata']['vault_cluster']['node_id'] == '1'
  include_recipe 'vault_cluster::initialize_vault'
else
  include_recipe 'vault_cluster::join_cluster'
end

if node['metadata']['vault_cluster']['enable_backup'] == 'true'
  node.normal['backup']['server_name'] = node['metadata']['vault_cluster']['backup_server']
  node.normal['backup']['role'] = 'vault'
  if node['metadata']['vault_cluster']['hostname'] && node['metadata']['vault_cluster']['domain']
    node.normal['backup']['fqdn'] = "#{node['metadata']['vault_cluster']['hostname']}.#{node['metadata']['vault_cluster']['domain']}"
  else
    node.normal['backup']['fqdn'] = node['ipaddress']
  end
  include_recipe 'bareos_server::install_client'
end

if node['metadata']['vault_cluster']['enable_monitoring'] == 'true'
  include_recipe 'vault_cluster::configure_monitoring'
end

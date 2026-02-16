#
# Cookbook:: vault
# Recipe:: default
#
# Copyright:: 2023, The Authors, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'vault_cluster_pki'
  action :nothing
end.run_action(:update)

node.normal['shared']['cert_ready'] = 'false'
node.normal['shared']['vault_ready'] = 'false'
node.save

include_recipe 'vault_cluster_pki::install_vault'
include_recipe 'vault_cluster_pki::configure_vault'

if node['metadata']['vault_cluster_pki']['node_id'] == '1'
  include_recipe 'vault_cluster_pki::initialize_vault'
else
  include_recipe 'vault_cluster_pki::join_cluster'
end

if node['metadata']['vault_cluster_pki']['enable_backup'] == 'true'
  node.normal['backup']['server_name'] = node['metadata']['vault_cluster_pki']['backup_server']
  node.normal['backup']['role'] = 'vault'
  include_recipe 'bareos_server::install_client'
end

if node['metadata']['vault_cluster_pki']['enable_monitoring'] == 'true'
  include_recipe 'vault_cluster_pki::configure_monitoring'
end

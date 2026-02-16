#
# Cookbook:: vault
# Recipe:: default
#
# Copyright:: 2023, The Authors, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'vault'
  action :nothing
end.run_action(:update)

include_recipe 'vault::install_vault'
include_recipe 'vault::ssl'

if node['metadata']['vault']['enable_backup'] == 'true'
  node.normal['backup']['server_name'] = node['metadata']['vault']['backup_server']
  node.normal['backup']['role'] = 'vault'
  include_recipe 'bareos_server::install_client'
end

if node['metadata']['vault']['enable_monitoring'] == 'true'
  include_recipe 'vault::configure_monitoring'
end

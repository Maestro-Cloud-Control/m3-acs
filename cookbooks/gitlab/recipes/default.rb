#
# Cookbook:: gits_server
# Recipe:: default
#
# Copyright:: 2023, The Authors, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'gitlab'
  action :nothing
end.run_action(:update)

include_recipe 'gitlab::install_server'

if node['metadata']['gitlab']['enable_backup'] == 'true'
  node.normal['backup']['server_name'] = node['metadata']['gitlab']['backup_server']
  node.normal['backup']['role'] = 'gitlab'
  include_recipe 'bareos_server::install_client'
end

if node['metadata']['gitlab']['enable_monitoring'] == 'true'
  include_recipe 'gitlab::configure_monitoring'
end
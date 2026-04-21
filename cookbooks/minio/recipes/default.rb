#
# Cookbook:: minio
# Recipe:: default
#
# Copyright:: 2023, The Authors, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'minio'
  action :nothing
end.run_action(:update)

include_recipe 'minio::install_prerequisities'
if node['metadata']['minio']['configure_kes'] == 'true'
  include_recipe 'minio::install_kes'
end
include_recipe 'minio::install_minio'

if node['metadata']['minio']['enable_backup'] == 'true'
  node.normal['backup']['server_name'] = node['metadata']['minio']['backup_server']
  node.normal['backup']['role'] = 'minio'
  if node['metadata']['minio']['hostname'] && node['metadata']['minio']['domain']
    node.normal['backup']['fqdn'] = "#{node['metadata']['minio']['hostname']}.#{node['metadata']['minio']['domain']}"
  else
    node.normal['backup']['fqdn'] = node['ipaddress']
  end
  include_recipe 'bareos_server::install_client'
end

if node['metadata']['minio']['enable_monitoring'] == 'true'
  include_recipe 'minio::configure_monitoring'
end
#
# Cookbook:: postgresql_rhel
# Recipe:: default
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Get metadata using eporch2
eporch2_meta_data 'meta_data' do
  name 'postgresql'
  action :nothing
end.run_action(:update)

include_recipe 'postgresql_14::update_attributes'
include_recipe 'postgresql_14::install_postgresql'
include_recipe 'postgresql_14::configure_postgresql'

log "is enable_backup: #{node['metadata']['postgresql']['enable_backup']}" do
  level :info
end
if node['metadata']['postgresql']['enable_backup'] == 'true'
  node.normal['backup']['server_name'] = node['metadata']['postgresql']['backup_server']
  node.normal['backup']['role'] = 'postgresql'
  include_recipe 'bareos_server::install_client'
end

if node['metadata']['postgresql']['enable_monitoring'] == 'true'
  include_recipe 'postgresql_14::configure_monitoring'
end
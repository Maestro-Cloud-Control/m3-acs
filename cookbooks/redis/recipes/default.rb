#
# Cookbook:: redis
# Recipe:: default
#
# Copyright:: 2025, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'redis'
  action :nothing
end.run_action(:update)

include_recipe 'redis::install_dependencies'
include_recipe 'redis::install_redis'

if node['metadata']['redis']['enable_monitoring'] == 'true'
  include_recipe 'redis::configure_monitoring'
end
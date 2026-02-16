#
# Cookbook:: postgresql_rhel
# Recipe:: default
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Get metadata using eporch2
eporch2_meta_data 'meta_data' do
  name 'postgresql_rhel'
  action :nothing
end.run_action(:update)

include_recipe 'postgresql_rhel::install_postgresql'
include_recipe 'postgresql_rhel::configure_postgresql'
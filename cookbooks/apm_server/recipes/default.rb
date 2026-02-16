#
# Cookbook:: apm_server
# Recipe:: default
#
# Copyright:: 2025, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'apm_server'
  action :nothing
end.run_action(:update)

include_recipe 'apm_server::install_repos'
include_recipe 'apm_server::install_apm_server'
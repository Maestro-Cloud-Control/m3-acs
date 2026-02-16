#
# Cookbook:: strapiio
# Recipe:: default
#
# Copyright:: 2025, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'strapiio'
  action :nothing
end.run_action(:update)

include_recipe "strapiio::install_strapi"

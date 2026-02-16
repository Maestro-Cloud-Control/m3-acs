#
# Cookbook:: jaeger
# Recipe:: default
#
# Copyright:: 2025, The Authors, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'jaeger'
  action :nothing
end.run_action(:update)

include_recipe 'jaeger::install_prerequisites'
include_recipe 'jaeger::install_jaeger'
include_recipe 'jaeger::configure_jaeger'
include_recipe 'jaeger::ssl'

#
# Cookbook Name:: elastic_stack
# Recipe:: default
#
# Copyright:: 2025, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'elastic_stack'
  action :nothing
end.run_action(:update)

include_recipe 'elastic_stack::install_elasticsearch'
include_recipe 'elastic_stack::install_kibana'
include_recipe 'elastic_stack::install_logstash'
include_recipe 'elastic_stack::install_filebeat'
include_recipe 'elastic_stack::ssl'
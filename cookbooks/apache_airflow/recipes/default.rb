#
# Cookbook:: apache_airflow
# Recipe:: default
#
# Copyright:: 2023, The Authors, All Rights Reserved.

eporch2_meta_data 'apache_airflow' do
  action :nothing
end.run_action(:update)

include_recipe 'apache_airflow::install_dependencies'
include_recipe 'apache_airflow::install_mysql'
include_recipe 'apache_airflow::install_airflow'
include_recipe 'apache_airflow::ssl'

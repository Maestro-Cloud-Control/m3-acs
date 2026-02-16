#
# Cookbook:: lamp
# Recipe:: apache
#
# Copyright:: 2023, All Rights Reserved.

service 'apache2' do
  extend       Apache2::Cookbook::Helpers
  service_name lazy { apache_platform_service_name }
  supports     restart: true, status: true, reload: true
  action       :nothing
end

apache2_install 'default' do
  listen node['apache']['listen_ports']
  mpm 'prefork'
end

template node['apache2']['conf_file'] do
  source   'apache/apache_app.conf.erb'
  owner    'root'
  group    'root'
  mode     '0644'
  action   :create
  variables(
    :apache2_dir  => node['apache2']['dir'],
    :apache2_port => node['apache']['listen_ports']
  )
  notifies :reload, 'service[apache2]'
end

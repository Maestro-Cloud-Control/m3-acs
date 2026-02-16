#
# Cookbook Name:: rds_acs
# Recipe:: postgresql
#
# Copyright 2023
#
# All rights reserved - Do Not Redistribute
#

unless node.run_state['user_pass'].nil?

  postgresql_install 'postgresql' do
    version node['rds_acs']['postgresql']['version']
    action :install
  end

  postgresql_service 'postgresql' do
    service_name 'postgresql'
    action [:enable, :start]
  end

  rds_acs_certs node['rds_acs']['ssl']['certs_dir'] do
    ca_common_name 'PostgreSQL Root CA'
    server_common_name node['fqdn']
    client_common_name 'RDS Client Certificate'
    key_size 2048
    ca_validity_days 3650
    cert_validity_days 365
    owner 'postgres'
    group 'postgres'
    action :create
    only_if { node['metadata']['rdb']['configure_ssl'] == 'true' }
  end

  template "/etc/postgresql/#{node['rds_acs']['postgresql']['version']}/main/postgresql.conf" do
    source 'postgresql/postgresql.conf.erb'
    owner 'postgres'
    group 'postgres'
    mode '0644'
    variables(
      port: node['metadata']['rdb']['port'] || 5432,
      version: node['rds_acs']['postgresql']['version'],
      ssl_cert_file: node['metadata']['rdb']['configure_ssl'] == 'true' ? "#{node['rds_acs']['ssl']['certs_dir']}/server.crt" : nil,
      ssl_key_file: node['metadata']['rdb']['configure_ssl'] == 'true' ? "#{node['rds_acs']['ssl']['certs_dir']}/server.key" : nil,
      ssl_ca_file: node['metadata']['rdb']['configure_ssl'] == 'true' ? "#{node['rds_acs']['ssl']['certs_dir']}/rootCA.crt" : nil
    )
    action :create
    notifies :restart, 'service[postgresql]'
    not_if { File.read("/etc/postgresql/#{node['rds_acs']['postgresql']['version']}/main/postgresql.conf").include?('MANUAL_CHANGE_ALLOWED') }
  end

  postgresql_role 'postgres' do
    unencrypted_password  node.run_state['root_pass']
    action                :set_password
  end

  postgresql_role node.run_state['db_user'] do
    sensitive             true
    superuser             true
    createdb              true
    createrole            true
    login                 true
    unencrypted_password  node.run_state['user_pass']
    action                [:create, :update, :set_password]
  end

  postgresql_access node.run_state['db_user'] do
    comment 'User access'
    type node['metadata']['rdb']['configure_ssl'] == 'true' ? "hostssl" : 'host'
    database 'all'
    user node.run_state['db_user']
    address '0.0.0.0/0'
    auth_method 'scram-sha-256'
    auth_options node['metadata']['rdb']['configure_ssl'] == 'true' ? "clientcert=verify-ca" : nil
    action [:create, :update]
  end

  postgresql_database node.run_state['db_name'] do
    owner node.run_state['db_user']
  end
end

service 'postgresql' do
  action :nothing
end

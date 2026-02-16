#
# Cookbook:: postgresql_rhel
# Recipe:: default
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Get metadata using eporch2
eporch2_meta_data 'meta_data' do
  name 'postgresql_patroni_cluster'
  action :nothing
end.run_action(:update)
node.save

node_id = node['metadata']['postgresql_patroni_cluster']['node_id']

case node_id
when /^psql\d+$/
  # PostgreSQL nodes (psql1, psql2, psql3, etc.)
  include_recipe "postgresql_patroni_cluster::setup_postgresql"
  include_recipe "postgresql_patroni_cluster::setup_patroni"
  if node['metadata']['postgresql_patroni_cluster']['enable_backup'] == 'true'
    node.normal['backup']['server_name'] = node['metadata']['postgresql_patroni_cluster']['backup_server']
    node.normal['backup']['role'] = 'postgresql'
    include_recipe 'bareos_server::install_client'
  end
when "haproxy"
  include_recipe "postgresql_patroni_cluster::setup_haproxy"
when "etcd"
  include_recipe "postgresql_patroni_cluster::setup_etcd"
end
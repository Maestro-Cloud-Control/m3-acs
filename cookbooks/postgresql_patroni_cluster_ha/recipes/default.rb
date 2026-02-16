#
# Cookbook:: postgresql_patroni_cluster_ha
# Recipe:: default
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Get metadata using eporch2
eporch2_meta_data 'meta_data' do
  name 'postgresql_patroni_cluster_ha'
  action :nothing
end.run_action(:update)
node.save

node_id = node['metadata']['postgresql_patroni_cluster_ha']['node_id']

case node_id
when /^psql\d+$/
  # PostgreSQL nodes (psql1, psql2, psql3, etc.)
  include_recipe "postgresql_patroni_cluster_ha::setup_postgresql"
  include_recipe "postgresql_patroni_cluster_ha::setup_patroni"
  if node['metadata']['postgresql_patroni_cluster_ha']['enable_backup'] == 'true'
    node.normal['backup']['server_name'] = node['metadata']['postgresql_patroni_cluster_ha']['backup_server']
    node.normal['backup']['role'] = 'postgresql'
    include_recipe 'bareos_server::install_client'
  end
when /^haproxy\d+$/
  # HAProxy nodes (haproxy1, haproxy2)
  include_recipe "postgresql_patroni_cluster_ha::setup_haproxy"
when /^etcd\d+$/
  # etcd nodes (etcd1, etcd2, etcd3)
  include_recipe "postgresql_patroni_cluster_ha::setup_etcd"
end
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

unique_id = node['metadata']['postgresql_patroni_cluster']['unique_id']
total_nodes = node['metadata']['postgresql_patroni_cluster']['total_nodes'].to_i
role_name = 'postgresql_patroni_cluster'
node_id = node['metadata']['postgresql_patroni_cluster']['node_id']

cluster_data 'wait_for_postgresql_patroni_cluster_nodes' do
  query "roles:#{role_name} AND metadata_postgresql_patroni_cluster_unique_id:#{unique_id}"
  chef_role role_name
  minimum_nodes total_nodes
  wait_for_nodes true
  action :wait
end

cluster_data 'discover_postgresql_patroni_cluster_nodes' do
  query "roles:#{role_name} AND metadata_postgresql_patroni_cluster_unique_id:#{unique_id}"
  chef_role role_name
  output_attribute 'ppc_cluster_nodes'
  update_hosts true
  action :update
end

case node_id
when /^etcd\d+$/
  include_recipe "postgresql_patroni_cluster::setup_etcd"
  if node['metadata']['postgresql_patroni_cluster']['enable_monitoring'] == 'true'
    include_recipe 'postgresql_patroni_cluster::configure_etcd_monitoring'
  end
when /^psql\d+$/
  include_recipe "postgresql_patroni_cluster::setup_postgresql"
  include_recipe "postgresql_patroni_cluster::setup_patroni"
  if node['metadata']['postgresql_patroni_cluster']['enable_backup'] == 'true'
    include_recipe 'postgresql_patroni_cluster::configure_backup'
  end

  if node['metadata']['postgresql_patroni_cluster']['enable_monitoring'] == 'true'
    include_recipe 'postgresql_patroni_cluster::configure_monitoring'
  end
when /^haproxy\d+$/
  include_recipe "postgresql_patroni_cluster::setup_haproxy"
  include_recipe 'postgresql_patroni_cluster::configure_haproxy_monitoring'
end

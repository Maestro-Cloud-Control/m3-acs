#
# Cookbook:: postgresql_cluster
# Recipe:: default
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Get metadata using eporch2
eporch2_meta_data 'meta_data' do
  name 'postgresql_cluster'
  action :nothing
end.run_action(:update)

node.save

# Include recipes based on node_id (1 = master, 2+ = replica)
node_id = node['metadata']['postgresql_cluster']['node_id'].to_i

if node_id == 1
  # Master node
  include_recipe 'postgresql_cluster::install_postgresql'
  include_recipe 'postgresql_cluster::configure_master'
elsif node_id > 1
  # Replica node
  include_recipe 'postgresql_cluster::install_postgresql'
  include_recipe 'postgresql_cluster::configure_replica'
else
  Chef::Log.error("Invalid PostgreSQL node_id: #{node_id}. Must be 1 (master) or >1 (replica)")
  raise "Invalid node_id configuration"
end

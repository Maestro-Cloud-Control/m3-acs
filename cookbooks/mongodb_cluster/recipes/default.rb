eporch2_meta_data 'meta_data' do
  name 'mongodb_cluster'
  action :nothing
end.run_action(:update)

node.save

# Include recipes based on node_id (1 = master, 2+ = replica)
node_id = node['metadata']['mongodb_cluster']['node_id'].to_i

if node_id == 1
  # Master node
  include_recipe 'mongodb_cluster::install_mongo'
  include_recipe 'mongodb_cluster::configure_master'
elsif node_id > 1
  # Replica node
  include_recipe 'mongodb_cluster::install_mongo'
  include_recipe 'mongodb_cluster::configure_replica'
else
  Chef::Log.error("Invalid MongoDB node_id: #{node_id}. Must be 1 (master) or >1 (replica)")
  raise "Invalid node_id configuration"
end

if node['metadata']['mongodb_cluster']['enable_backup'] == 'true'
  node.normal['backup']['server_name'] = node['metadata']['mongodb_cluster']['backup_server']
  node.normal['backup']['role'] = 'mongodb'
  include_recipe 'bareos_server::install_client'
  include_recipe 'mongodb_cluster::configure_backup'
end

if node['metadata']['mongodb_cluster']['enable_monitoring'] == 'true'
  include_recipe 'mongodb_cluster::configure_monitoring'
end
eporch2_meta_data 'meta_data' do
  name 'mongodb_cluster'
  action :nothing
end.run_action(:update)

node.save

log "MongoDB Cluster: Starting setup for node #{node['metadata']['mongodb_cluster']}"

unique_id = node['metadata']['mongodb_cluster']['unique_id']
cluster_size = node['metadata']['mongodb_cluster']['cluster_size'].to_i
role_name = 'mongodb_cluster'

cluster_data 'wait_for_mongodb_cluster_nodes' do
  query "roles:#{role_name} AND metadata_mongodb_cluster_unique_id:#{unique_id}"
  chef_role role_name
  minimum_nodes cluster_size
  wait_for_nodes true
  action :wait
end

cluster_data 'discover_mongodb_cluster_nodes' do
  query "roles:#{role_name} AND metadata_mongodb_cluster_unique_id:#{unique_id}"
  chef_role role_name
  output_attribute 'mongodb_cluster_nodes'
  update_hosts true
  action :update
end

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
  if node['metadata']['mongodb_cluster']['hostname'] && node['metadata']['mongodb_cluster']['domain']
    node.normal['backup']['fqdn'] = "#{node['metadata']['mongodb_cluster']['hostname']}.#{node['metadata']['mongodb_cluster']['domain']}"
  else
    node.normal['backup']['fqdn'] = node['ipaddress']
  end
  include_recipe 'bareos_server::install_client'
  include_recipe 'mongodb_cluster::configure_backup'
end

if node['metadata']['mongodb_cluster']['enable_monitoring'] == 'true'
  include_recipe 'mongodb_cluster::configure_monitoring'
end
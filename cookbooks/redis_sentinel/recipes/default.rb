eporch2_meta_data 'meta_data' do
  name 'redis_sentinel'
  action :nothing
end.run_action(:update)

# Use cluster_data resource for node discovery and /etc/hosts management
unique_id = node['metadata']['redis_sentinel']['unique_id']
setup_haproxy = node['metadata']['redis_sentinel']['setup_haproxy'] == 'true'
cluster_size = setup_haproxy ? node['metadata']['redis_sentinel']['cluster_size'].to_i + 1 : node['metadata']['redis_sentinel']['cluster_size'].to_i
role_name = 'redis_sentinel'

cluster_data 'wait_for_redis_nodes' do
  query "roles:#{role_name} AND metadata_redis_sentinel_unique_id:#{unique_id}"
  chef_role role_name
  minimum_nodes cluster_size
  wait_for_nodes true
  action :wait
end

cluster_data 'discover_redis_nodes' do
  query "roles:#{role_name} AND metadata_redis_sentinel_unique_id:#{unique_id}"
  chef_role role_name
  output_attribute 'redis_cluster_nodes'
  update_hosts true
  action :update
end

node.save

if node['metadata']['redis_sentinel']['node_id'].match?(/\A\d+\z/)
  include_recipe 'redis_sentinel::install_dependencies'
  include_recipe 'redis_sentinel::install_redis'
  include_recipe 'redis_sentinel::sentinel'

  if node['metadata']['redis_sentinel']['enable_backup'] == 'true'
    node.normal['backup']['server_name'] = node['metadata']['redis_sentinel']['backup_server']
    node.normal['backup']['role'] = 'redis'
    if node['metadata']['redis_sentinel']['hostname'] && node['metadata']['redis_sentinel']['domain']
      node.normal['backup']['fqdn'] = "#{node['metadata']['redis_sentinel']['hostname']}.#{node['metadata']['redis_sentinel']['domain']}"
    else
      node.normal['backup']['fqdn'] = node['ipaddress']
    end
    include_recipe 'bareos_server::install_client'
  end

  if node['metadata']['redis_sentinel']['enable_monitoring'] == 'true'
    include_recipe 'redis_sentinel::configure_monitoring'
  end
else
  include_recipe 'redis_sentinel::setup_haproxy'
end

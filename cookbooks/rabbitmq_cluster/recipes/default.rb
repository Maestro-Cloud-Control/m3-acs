eporch2_meta_data 'meta_data' do
  name 'rabbitmq_cluster'
  action :nothing
end.run_action(:update)

node.save

unique_id = node['metadata']['rabbitmq_cluster']['unique_id']
node_id = node['metadata']['rabbitmq_cluster']['node_id'].to_i
setup_haproxy = node['metadata']['rabbitmq_cluster']['setup_haproxy'] == 'true'
cluster_size = setup_haproxy ? node['metadata']['rabbitmq_cluster']['cluster_size'].to_i + 1 : node['metadata']['rabbitmq_cluster']['cluster_size'].to_i
role_name = 'rabbitmq_cluster'

cluster_data 'wait_for_rabbitmq_cluster_nodes' do
  query "roles:#{role_name} AND metadata_rabbitmq_cluster_unique_id:#{unique_id}"
  chef_role role_name
  minimum_nodes cluster_size
  wait_for_nodes true
  action :wait
end

cluster_data 'discover_rabbitmq_cluster_nodes' do
  query "roles:#{role_name} AND metadata_rabbitmq_cluster_unique_id:#{unique_id}"
  chef_role role_name
  output_attribute 'rabbitmq_cluster_nodes'
  update_hosts true
  action :update
end


if node['metadata']['rabbitmq_cluster']['node_id'].match?(/\A\d+\z/)
  include_recipe 'rabbitmq_cluster::install_rabbitmq'
  include_recipe 'rabbitmq_cluster::configure_rabbitmq'
  if node['metadata']['rabbitmq_cluster']['enable_monitoring'] == 'true'
    include_recipe 'rabbitmq_cluster::configure_monitoring'
  end
else
  include_recipe 'rabbitmq_cluster::setup_haproxy'
end
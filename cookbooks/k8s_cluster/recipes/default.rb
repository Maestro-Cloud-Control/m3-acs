#
# Cookbook:: k8s_cluster
# Recipe:: default
#
# Copyright:: 2026, All Rights Reserved.

eporch2_meta_data 'k8s' do
  name 'k8s_cluster'
  action :nothing
end.run_action(:update)
node.save

unique_id = node['metadata']['k8s_cluster']['unique_id']
node_id = node['metadata']['k8s_cluster']['node_id']
role_name = 'k8s_cluster'
cluster_size = node['metadata']['k8s_cluster']['cluster_size'].to_i

cluster_data 'Wait for k8s nodes' do
  query "roles:#{role_name} AND metadata_k8s_cluster_unique_id:#{unique_id}"
  chef_role role_name
  minimum_nodes cluster_size
  wait_for_nodes true
  action :wait
end

cluster_data 'Discover for k8s nodes' do
  query "roles:#{role_name} AND metadata_k8s_cluster_unique_id:#{unique_id}"
  chef_role role_name
  output_attribute 'k8s_cluster_nodes'
  update_hosts true
  action :update
end

case node_id
when /^server\d+$/, /^worker\d+$/
  include_recipe 'k8s_cluster::install_rke'
when "haproxy"
  include_recipe 'k8s_cluster::install_haproxy'
end

if node['metadata']['k8s_cluster']['enable_monitoring'] == 'true'
  include_recipe 'k8s_cluster::configure_monitoring'
end

if node['metadata']['k8s_cluster']['enable_backup'] == 'true' && node_id =~ /^server\d+$/s
  node.normal['backup']['server_name'] = node['metadata']['k8s_cluster']['backup_server']
  node.normal['backup']['role'] = 'k8s_cluster'
  if node['metadata']['k8s_cluster']['hostname'] && node['metadata']['k8s_cluster']['domain']
    node.normal['backup']['fqdn'] = "#{node['metadata']['k8s_cluster']['hostname']}.#{node['metadata']['k8s_cluster']['domain']}"
  else
    node.normal['backup']['fqdn'] = node['ipaddress']
  end
  include_recipe 'bareos_server::install_client'
end
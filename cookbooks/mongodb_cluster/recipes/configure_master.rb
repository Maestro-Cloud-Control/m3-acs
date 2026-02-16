#
# Cookbook:: mongodb_cluster
# Recipe:: configure_master
#
# Copyright:: 2025, The Authors, All Rights Reserved.

node_id = node['metadata']['mongodb_cluster']['node_id']
unique_id = node['metadata']['mongodb_cluster']['unique_id']
configure_ssl = node['metadata']['mongodb_cluster']['configure_ssl'] == 'true'
admin_user_name = node['metadata']['mongodb_cluster']['admin_name']
admin_user_password = node['metadata']['mongodb_cluster']['admin_password']
port = node['metadata']['mongodb_cluster']['port']
node_count = node['metadata']['mongodb_cluster']['cluster_size'].to_i

node.normal['shared']['cert_ready'] = 'false'
node.normal['shared']['mongod_ready'] = 'false'
node.save

mongo_replset 'mongodb1' do
  replset_name node['mongodb']['replset']
  primary true
  data_dir node['mongodb']['data_dir']
  domain lazy {node['mongodb_cluster']['nodes']["#{node_id}"]['dns']}
  admin_user admin_user_name
  admin_password admin_user_password
  action [:bootstrap, :create]
  tls configure_ssl 
  node_count node_count   
end
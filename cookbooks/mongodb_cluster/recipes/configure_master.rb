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

ruby_block 'build service_secret' do
  block do
    require 'base64'
    require 'json'

    cluster_nodes = node.run_state['mongodb_cluster_nodes']
    ssl_dir       = node['mongodb']['ssl_dir']
    replset       = node['mongodb']['replset']

    mongo_nodes = cluster_nodes.select { |n| n['hostname'] =~ /\d+$/ }.sort_by { |n| n['hostname'] }

    host_list = mongo_nodes.map { |n| "#{n['fqdn']}:#{port}" }.join(',')
    scheme    = configure_ssl ? 'mongodb' : 'mongodb'
    uri       = "#{scheme}://#{host_list}/?replicaSet=#{replset}"

    secrets = {
      'username'   => admin_user_name,
      'password'   => admin_user_password,
      'port'       => port.to_s,
      'replicaset' => replset,
      'host'       => host_list,
      'uri'        => uri,
    }

    # Add per-node address entries: address (node1), address2 (node2), ...
    mongo_nodes.each_with_index do |n, idx|
      key = idx == 0 ? 'address' : "address#{idx + 1}"
      secrets[key] = n['fqdn']
    end

    if configure_ssl
      secrets['cacert'] = Base64.strict_encode64(::File.read("#{ssl_dir}/CAs/public.crt"))
      secrets['cert']   = Base64.strict_encode64(::File.read("#{ssl_dir}/client/client.crt"))
      secrets['key']    = Base64.strict_encode64(::File.read("#{ssl_dir}/client/client.key"))
    end

    node.run_state['service_secret'] = secrets
  end
  only_if { node_id == '1' }
end

file '/etc/cinc/service_secret.json' do
  owner     'root'
  group     'root'
  mode      '0600'
  sensitive true
  content   lazy { JSON.pretty_generate(node.run_state['service_secret']) }
  action    :create
  only_if { node_id == '1' }
end
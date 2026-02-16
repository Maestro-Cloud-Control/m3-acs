node_id = node['metadata']['mongodb_cluster']['node_id']
unique_id = node['metadata']['mongodb_cluster']['unique_id']
domain = node['metadata']['mongodb_cluster']['domain']
configure_ssl = node['metadata']['mongodb_cluster']['configure_ssl'] == 'true'
admin_user_name = node['metadata']['mongodb_cluster']['admin_name']
admin_user_password = node['metadata']['mongodb_cluster']['admin_password']
port = node['metadata']['mongodb_cluster']['port']
node_count = node['metadata']['mongodb_cluster']['cluster_size'].to_i
use_pki_cert = node['metadata']['mongodb_cluster']['use_pki_cert'] == 'true'


node.normal['shared']['mongod_ready'] = ::File.exist?('/etc/cinc/.mongodb_initialized') ? 'true' : 'false'

if configure_ssl  && (::File.exist?('/etc/cinc/.mongodb_initialized') == false)
  log "Retrieving SSL certificates from master node"
  
  # Wait for certificate generation on the master node
  ruby_block 'Wait for certificate generation on master node...' do
    block do
      require 'chef/search/query'
      query = Chef::Search::Query.new
      tries = 0
      cert_ready = nil
      until cert_ready == 'true' || tries >= 30
        search_result = query.search(:node, "roles:mongodb_cluster AND metadata_mongodb_cluster_unique_id:#{unique_id} AND shared_cert_ready:true AND metadata_mongodb_cluster_node_id:1")
        unless search_result.first.empty?
          cert_ready = search_result.first.first['shared']['cert_ready']
        end
        Chef::Log.info("Waiting for certificate generation on master node... #{cert_ready}")
        sleep 10
        tries += 1
      end

      if cert_ready != 'true'
        raise 'Certificate generation on master node timed out.'
      end
      
      Chef::Log.info("Certificate generation completed. Retrieving certificates from master node...")
      master_node = search_result.first.first
      node.normal['shared'] ||= {}
      node.normal['shared']['root_ca_crt'] = master_node['shared']['root_ca_crt']
      node.normal['shared']['server_pem'] = master_node['shared']['server_pem']
      node.normal['shared']['client_pem'] = master_node['shared']['client_pem']
      node.normal['shared']['mongodb_key'] = master_node['shared']['mongodb_key']
      node.save
    end
    action :run
  end

  # Create certificate directories
  dirs = [
    "#{node['mongodb']['ssl_dir']}",
    "#{node['mongodb']['ssl_dir']}/CAs",
  ]

  dirs.each do |dir|
    directory dir do
      owner node['mongodb']['user']
      group node['mongodb']['group']
      mode '0755'
      recursive true
      action :create
    end
  end

  # Create certificate files from shared attributes
  file node['mongodb']['ssl_ca_file'] do
    content lazy { node['shared']['root_ca_crt'] }
    owner node['mongodb']['user']
    group node['mongodb']['group']
    mode '0644'
    action :create
  end

  file node['mongodb']['ssl_server_file'] do
    content lazy { node['shared']['server_pem'] }
    owner node['mongodb']['user']
    group node['mongodb']['group']
    mode '0600'
    action :create
  end

  file node['mongodb']['ssl_client_file'] do
    content lazy { node['shared']['client_pem'] }
    owner node['mongodb']['user']
    group node['mongodb']['group']
    mode '0600'
    action :create
  end

  log "SSL certificates retrieved and configured for mongodb#{node_id}.#{domain}"
end

file node['mongodb']['key_file'] do
  content lazy { node['shared']['mongodb_key'] }
  owner node['mongodb']['user']
  group node['mongodb']['group']
  mode '0400'
  action :create
end
log "Keyfile retrieved and configured for mongodb#{node_id}.#{domain}"

mongo_replset "mongodb#{node_id}" do
  replset_name 'replset'
  primary false
  data_dir node['mongodb']['data_dir']
  domain lazy {node['mongodb_cluster']['nodes']["#{node_id}"]['dns']}
  admin_user admin_user_name
  admin_password admin_user_password
  action [:bootstrap, :create]
  tls configure_ssl  
  node_count node_count     
end
mariadb_repository 'installs repo' do
  version node['mariadb']['version']
end

if node.role?('mariadb_async_primary')

  mariadb_server_install 'package' do
    action [:install, :create]
    version node['mariadb']['version']
    password node['mariadb']['primary']['root']['password']
  end

  mariadb_server_configuration 'MariaDB Server Configuration' do
    version node['mariadb']['version']
    mysqld_bind_address '0.0.0.0'
    replication_server_id '1'
    replication_options node['mariadb']['replicate_deny']
  end

  # Replica user
  mariadb_user node['mariadb']['replica']['user'] do
    ctrl_password node['mariadb']['primary']['root']['password']
    password node['mariadb']['replica']['password']
    host '%'
    privileges [:all] # Also it's needed to fix problem with "replication slave" privilege in MySQL
    action :grant
  end

  # Admin user
  mariadb_user 'admin' do
    ctrl_password node['mariadb']['primary']['root']['password']
    password node['mariadb']['admin']['password']
    host '%'
    privileges [:all]
    action :grant
  end
end

if node.role?('mariadb_async_replica')

  node.default['mariadb']['is_replica'] = true

  replica_node = search(:node, 'roles:mariadb_async_replica',
    filter_result: {
      server_id: %w{mariadb replica server_id}
    }
  )

  server_ids = replica_node.map{|x| x['server_id']}
  Chef::Log.info(server_ids)
  if server_ids.empty? == true
    Chef::Log.info("===========================================================")
    Chef::Log.info("No replica nodes detected. Setting server id = 2")
    node.override['mariadb']['replica']['server_id'] = 2
    Chef::Log.info("===========================================================")
  else
    Chef::Log.info("===========================================================")
    Chef::Log.info("Default server_id value: #{node['mariadb']['replica']['server_id']}")
    node.override['mariadb']['replica']['server_id'] = server_ids.max() + 1
    Chef::Log.info("New server_id value: #{node['mariadb']['replica']['server_id']}")
    Chef::Log.info("===========================================================")
  end

  primary_node_fqdn = search(:node, 'roles:mariadb_async_primary',
    filter_result: {
      fqdn: %w(fqdn),
    }
  )
  primary_node_fqdn = primary_node_fqdn.map{|x| x['fqdn']}
  node.default['mariadb']['replica']['primary_node_fqdn'] = primary_node_fqdn[0]

  Chef::Log.info("===========================================================")
  Chef::Log.info("Primary node found: #{primary_node_fqdn[0]}")
  Chef::Log.info("===========================================================")
  Chef::Log.info("Server_ids found:: #{replica_node}")
  Chef::Log.info("Maximum value of server_id from all replica nodes: #{server_ids.max}")
  Chef::Log.info("===========================================================")

  mariadb_server_install 'package' do
    action [:install, :create]
    version node['mariadb']['version']
    password node['mariadb']['replica']['root']['password']
  end

  mariadb_server_configuration 'MariaDB Server Configuration' do
    version node['mariadb']['version']
    replication_server_id node['mariadb']['replica']['server_id'].to_s
    replication_options node['mariadb']['replicate_deny']
  end

  mariadb_database 'deny replicate mysqldb' do
    password node['mariadb']['replica']['root']['password']
    sql "SET GLOBAL replicate_ignore_db='mysql,information_schema,performance_schema';"
    action :query
  end

  mariadb_replication "slave_#{node['hostname']}" do
    action [:add, :start]
    password node['mariadb']['replica']['root']['password']
    master_user node['mariadb']['replica']['user']
    master_password node['mariadb']['replica']['password']
    master_host node['mariadb']['replica']['primary_node_fqdn']
    master_use_gtid 'current_pos'
    master_connect_retry '10'
  end

  # Admin user
  mariadb_user 'admin' do
    ctrl_password node['mariadb']['primary']['root']['password']
    password node['mariadb']['admin']['password']
    host '%'
    privileges [:all]
    action :grant
  end
end

service 'mariadb' do
  action :start
end

include_recipe 'mariadb_replication::ssl'
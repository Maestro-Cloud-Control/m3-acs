#
# Cookbook:: postgresql_patroni_cluster_ha
# Recipe:: install_patroni
#
# Installs and configures Patroni for PostgreSQL HA
#

# Install required packages
case node['platform_family']
when 'debian', 'ubuntu'
  package %w(python3 python3-pip python3-dev libpq-dev) do
    action :install
  end
when 'rhel', 'fedora'
  package %w(python3 python3-pip python3-devel postgresql-devel) do
    action :install
  end
end

# Install Patroni via pip globally
execute 'install patroni' do
  command "pip3 install patroni[etcd3]==#{node['patroni']['version']} psycopg2-binary"
  not_if 'which patroni'
  live_stream true
end

# Create patroni configuration directory
directory node['patroni']['config_dir'] do
  owner node['patroni']['user']
  group node['patroni']['group']
  mode '0755'
  action :create
end

# Create patroni log directory
directory node['patroni']['log_dir'] do
  owner node['patroni']['user']
  group node['patroni']['group']
  mode '0755'
  recursive true
  action :create
end

# Get cluster configuration from metadata
unique_id = node['metadata']['postgresql_patroni_cluster_ha']['unique_id']
node_id = node['metadata']['postgresql_patroni_cluster_ha']['node_id']
domain = node['metadata']['postgresql_patroni_cluster_ha']['domain']
configure_ssl = node['metadata']['postgresql_patroni_cluster_ha']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['postgresql_patroni_cluster_ha']['use_pki_cert'] == 'true'
postgresql_port = node['metadata']['postgresql_patroni_cluster_ha']['postgresql_port'] || '5432'
replication_password = node['metadata']['postgresql_patroni_cluster_ha']['replication_password']
admin_user_name = node['metadata']['postgresql_patroni_cluster_ha']['admin_user_name'] || 'admin'
admin_user_password = node['metadata']['postgresql_patroni_cluster_ha']['admin_user_password']
database_name = node['metadata']['postgresql_patroni_cluster_ha']['database_name'] || 'app_db'

# Get cluster info from stored attributes (already collected in install_postgresql)
cluster_info = node['postgresql_patroni_cluster_ha']['cluster_info']
etcd_hosts = cluster_info['etcd_nodes'].map { |node| node['dns_name'] }
node_dns = nil

# Find current node's DNS name
cluster_info['psql_nodes'].each do |psql_node|
  if psql_node['node_id'] == node_id
    node_dns = psql_node['dns_name']
    break
  end
end

# Retrieve etcd authentication credentials from etcd1 node
ruby_block 'Retrieve etcd credentials from etcd1' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    tries = 0
    etcd_user = nil
    etcd_password = nil
    
    until (etcd_user && etcd_password) || tries >= 60
      search_result = query.search(:node, "metadata_postgresql_patroni_cluster_ha_unique_id:#{unique_id} AND metadata_postgresql_patroni_cluster_ha_node_id:etcd1")
      unless search_result.first.empty?
        etcd_node = search_result.first.first
        if etcd_node['shared'] && etcd_node['shared']['etcd_patroni_user'] && etcd_node['shared']['etcd_patroni_password']
          etcd_user = etcd_node['shared']['etcd_patroni_user']
          etcd_password = etcd_node['shared']['etcd_patroni_password']
        end
      end
      
      unless etcd_user && etcd_password
        Chef::Log.info("Waiting for etcd authentication credentials from etcd1...")
        sleep 10
        tries += 1
      end
    end

    if etcd_user && etcd_password
      node.normal['patroni']['etcd']['username'] = etcd_user
      node.normal['patroni']['etcd']['password'] = etcd_password
      node.save
      Chef::Log.info("Retrieved etcd authentication credentials from etcd1")
    else
      Chef::Log.warn("Could not retrieve etcd credentials, Patroni will attempt without authentication")
    end
  end
  action :run
end

# Setup SSL certificates if enabled
if configure_ssl
  if use_pki_cert
    # Reuse PostgreSQL certificates directly - just point to the same directory
    Chef::Log.info("Patroni will use PostgreSQL certificates from #{node['postgresql']['certs_dir']}")
    
    # Override patroni certs_dir to point to postgresql certs_dir
    node.override['patroni']['certs_dir'] = node['postgresql']['certs_dir']
    
    Chef::Log.info("Patroni configured to use PostgreSQL PKI certificates directly")
  else
    # Use self-signed certificates from shared attributes (distributed via etcd1)
    directory node['patroni']['certs_dir'] do
      owner node['patroni']['user']
      group node['patroni']['group']
      mode '0755'
      recursive true
      action :create
    end

    file "#{node['patroni']['certs_dir']}/rootCA.crt" do
      content lazy { node['shared']['root_ca_crt'] }
      owner node['patroni']['user']
      group node['patroni']['group']
      mode '0644'
      action :create
    end

    file "#{node['patroni']['certs_dir']}/server.key" do
      content lazy { node['shared']["#{node_id}_server_key"] }
      owner node['patroni']['user']
      group node['patroni']['group']
      mode '0600'
      action :create
    end

    file "#{node['patroni']['certs_dir']}/server.crt" do
      content lazy { node['shared']["#{node_id}_server_crt"] }
      owner node['patroni']['user']
      group node['patroni']['group']
      mode '0644'
      action :create
    end

    file "#{node['patroni']['certs_dir']}/client.key" do
      content lazy { node['shared']['client_key'] }
      owner node['patroni']['user']
      group node['patroni']['group']
      mode '0600'
      action :create
    end

    file "#{node['patroni']['certs_dir']}/client.crt" do
      content lazy { node['shared']['client_crt'] }
      owner node['patroni']['user']
      group node['patroni']['group']
      mode '0644'
      action :create
    end
    
    Chef::Log.info("SSL certificates from shared attributes configured for Patroni on node #{node_id}")
  end
end

# Generate Patroni configuration
template node['patroni']['config_file'] do
  source 'patroni.yml.erb'
  owner node['patroni']['user']
  group node['patroni']['group']
  mode '0600'
  variables(
    scope: node['patroni']['scope'],
    node_name: node_id,
    node_dns: node_dns,
    etcd_hosts: etcd_hosts,
    etcd_username: lazy {node['patroni']['etcd']['username']},
    etcd_password: lazy {node['patroni']['etcd']['password']},
    configure_ssl: configure_ssl,
    postgresql_port: postgresql_port,
    replication_password: replication_password,
    admin_user_name: admin_user_name,
    admin_user_password: admin_user_password,
    superuser_ssl_mode: configure_ssl ? 'verify-full' : 'prefer',
    superuser_ssl_root_cert: "#{node['patroni']['certs_dir']}/rootCA.crt",
    superuser_ssl_cert: "#{node['patroni']['certs_dir']}/server.crt",
    superuser_ssl_key: "#{node['patroni']['certs_dir']}/server.key",
    replication_ssl_mode: configure_ssl ? 'verify-full' : 'prefer',
    replication_ssl_root_cert: "#{node['patroni']['certs_dir']}/replicator/rootCA.crt",
    replication_ssl_cert: "#{node['patroni']['certs_dir']}/replicator/server.crt",
    replication_ssl_key: "#{node['patroni']['certs_dir']}/replicator/server.key",
    database_name: database_name,
    data_dir: node['postgresql']['data_dir'],
    bin_dir: node['postgresql']['bin_dir'],
    config_dir: node['postgresql']['conf_dir'],
    wal_dir: node['postgresql']['wal_dir']
  )
  action :create
end

# Create systemd service file
template '/etc/systemd/system/patroni.service' do
  source 'patroni.service.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    user: node['patroni']['user'],
    group: node['patroni']['group'],
    config_file: node['patroni']['config_file']
  )
  action :create
  notifies :run, 'execute[systemctl daemon-reload]', :immediately
end

execute 'systemctl daemon-reload' do
  command 'systemctl daemon-reload'
  action :nothing
end

# Sleep for secondary nodes to allow primary to initialize first
if %w(psql2 psql3).include?(node_id)
  Chef::Log.info("Secondary node #{node_id} sleeping 20 seconds to allow primary initialization")
  chef_sleep 'wait for primary initialization' do
    seconds 20
  end
end

if node['platform_family'] == 'rhel'
  execute 'Open Patroni REST API port in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=8008/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end

# Enable and start Patroni
service 'patroni' do
  action [:enable, :start]
end

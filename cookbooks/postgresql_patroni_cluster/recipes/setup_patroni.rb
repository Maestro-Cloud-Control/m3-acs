#
# Cookbook:: postgresql_patroni_cluster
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

# Get cluster configuration from metadata
unique_id = node['metadata']['postgresql_patroni_cluster']['unique_id']
node_id = node['metadata']['postgresql_patroni_cluster']['node_id']
domain = node['metadata']['postgresql_patroni_cluster']['domain']
configure_ssl = node['metadata']['postgresql_patroni_cluster']['configure_ssl'] == 'true'
postgresql_port = node['metadata']['postgresql_patroni_cluster']['postgresql_port'] || '5432'
replication_password = node['metadata']['postgresql_patroni_cluster']['replication_password']
admin_user_name = node['metadata']['postgresql_patroni_cluster']['admin_user_name'] || 'admin'
admin_user_password = node['metadata']['postgresql_patroni_cluster']['admin_user_password']
database_name = node['metadata']['postgresql_patroni_cluster']['database_name'] || 'app_db'

# Get cluster info from stored attributes (already collected in install_postgresql)
cluster_info = node['postgresql_patroni_cluster']['cluster_info']
etcd_host = cluster_info['etcd']['dns_name']
node_dns = nil

# Find current node's DNS name
cluster_info['psql_nodes'].each do |psql_node|
  if psql_node['node_id'] == node_id
    node_dns = psql_node['dns_name']
    break
  end
end

# Setup SSL certificates if enabled (certificates should already be in node['shared'] from setup_postgresql)
if configure_ssl
  directory node['patroni']['certs_dir'] do
    owner node['patroni']['user']
    group node['patroni']['group']
    mode '0755'
    recursive true
    action :create
  end

  # Use certificates already retrieved in setup_postgresql recipe
  # Copy from PostgreSQL certs directory or use shared attributes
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
  
  Chef::Log.info("SSL certificates will be configured for Patroni on node #{node_id}")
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
    etcd_host: etcd_host,
    configure_ssl: configure_ssl,
    postgresql_port: postgresql_port,
    replication_password: replication_password,
    admin_user_name: admin_user_name,
    admin_user_password: admin_user_password,
    replication_ssl_mode: configure_ssl ? 'verify-ca' : 'prefer',
    replication_ssl_root_cert: "#{node['patroni']['certs_dir']}/rootCA.crt",
    replication_ssl_cert: "#{node['patroni']['certs_dir']}/client.crt",
    replication_ssl_key: "#{node['patroni']['certs_dir']}/client.key",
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

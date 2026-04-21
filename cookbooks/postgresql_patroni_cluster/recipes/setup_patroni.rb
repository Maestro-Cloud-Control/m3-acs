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

# Create patroni log directory
directory '/var/log/patroni' do
  owner node['patroni']['user']
  group node['patroni']['group']
  mode '0755'
  recursive true
  action :create
end

# Get cluster configuration from metadata
unique_id = node['metadata']['postgresql_patroni_cluster']['unique_id']
node_id = node['metadata']['postgresql_patroni_cluster']['node_id']
hostname = node['metadata']['postgresql_patroni_cluster']['hostname']
domain = node['metadata']['postgresql_patroni_cluster']['domain']
configure_ssl = node['metadata']['postgresql_patroni_cluster']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['postgresql_patroni_cluster']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['postgresql_patroni_cluster']['vault_service_name']
admin_user_name = node['metadata']['postgresql_patroni_cluster']['admin_user_name'] || 'admin'
admin_user_password = node['metadata']['postgresql_patroni_cluster']['admin_user_password']
database_name = node['metadata']['postgresql_patroni_cluster']['database_name'] || 'app_db'
etcd_user_password = node['metadata']['postgresql_patroni_cluster']['etcd_user_password']
replication_password = node['metadata']['postgresql_patroni_cluster']['replication_password']

# Populate etcd data from cluster_data resource
ruby_block 'populate_etcd_cluster_data' do
  block do
    cluster_nodes = node.run_state['ppc_cluster_nodes']

    # Build etcd members list from nodes where hostname contains 'etcd'
    etcd_members = cluster_nodes.select { |n| n['hostname'] =~ /etcd/i }.map do |n|
      node_hostname = n['hostname']
      node_domain = n['domain']
      "#{node_hostname}.#{domain}:2379"
    end

    node.run_state['etcd_members'] = etcd_members
    Chef::Log.info("ETCD cluster members: #{etcd_members}")
  end
  action :run
end

# Generate Patroni configuration
template node['patroni']['config_file'] do
  source 'patroni.yml.erb'
  owner node['patroni']['user']
  group node['patroni']['group']
  mode '0600'
  variables(
    configure_ssl: configure_ssl,
    scope: node['patroni']['scope'],
    node_name: node_id,
    node_dns: "#{hostname}.#{domain}",
    certs_dir: node['patroni']['certs_dir'],
    etcd_hosts: lazy { node.run_state['etcd_members'] },
    etcd_username: node['etcd']['auth']['patroni_user'],
    etcd_password: etcd_user_password,
    postgresql_port: 5432,
    replication_password: replication_password,
    admin_user_name: admin_user_name,
    admin_user_password: admin_user_password,
    superuser_ssl_mode: configure_ssl ? 'verify-full' : 'prefer',
    superuser_ssl_root_cert: "#{node['postgresql']['certs_dir']}/ca.crt",
    superuser_ssl_cert: "#{node['postgresql']['certs_dir']}/postgres.crt",
    superuser_ssl_key: "#{node['postgresql']['certs_dir']}/postgres.key",
    replication_ssl_mode: configure_ssl ? 'verify-full' : 'prefer',
    replication_ssl_root_cert: "#{node['postgresql']['certs_dir']}/ca.crt",
    replication_ssl_cert: "#{node['postgresql']['certs_dir']}/replicator.crt",
    replication_ssl_key: "#{node['postgresql']['certs_dir']}/replicator.key",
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
  Chef::Log.info("Secondary node #{node_id} sleeping 10 seconds to allow primary initialization")
  chef_sleep 'wait for primary initialization' do
    seconds 10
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

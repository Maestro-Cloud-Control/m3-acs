#
# Cookbook:: postgresql_rhel
# Recipe:: configure_master
#
# Copyright:: 2025, The Authors, All Rights Reserved.

configure_ssl = node['metadata']['postgresql_rhel']['configure_ssl'] == 'true'
domain = node['metadata']['postgresql_rhel']['domain']
admin_user_name = node['metadata']['postgresql_rhel']['admin_user_name']
admin_user_password = node['metadata']['postgresql_rhel']['admin_user_password']
database_name = node['metadata']['postgresql_rhel']['database_name']
db_user = node['metadata']['postgresql_rhel']['user_name']
db_user_password = node['metadata']['postgresql_rhel']['user_password']
port = node['metadata']['postgresql_rhel']['port']

# Update /etc/hosts with PostgreSQL cluster nodes
file '/etc/hosts' do
  content lazy {
    hosts_content = ::File.read('/etc/hosts')
    # Remove existing PostgreSQL cluster entries
    hosts_content = hosts_content.gsub(/^.*postgresql[123].*$/,'')
    hosts_content = hosts_content.gsub(/^# PostgreSQL$/,'')
    
    # Add current node's domain to private IP mapping
    cluster_entry = "#{node['ipaddress']} #{domain}\n"
    
    hosts_content + "\n# PostgreSQL \n" + cluster_entry
  }
  owner 'root'
  group 'root'
  mode '0644'
  action :create
  not_if { ::File.read('/etc/hosts').include?('# PostgreSQL') || configure_ssl == false }
end

# Generate certificates using postgresql_certs resource with lazy domain collection
postgresql_certs '/etc/ssl/postgresql' do
  ca_common_name 'PostgreSQL Cluster Root CA'
  server_common_name node['fqdn']
  client_common_name 'PostgreSQL Cluster Client Certificate'
  key_size 2048
  ca_validity_days 3650
  cert_validity_days 365
  owner node['postgresql_rhel']['user']
  group node['postgresql_rhel']['group']
  domain domain
  san_dns lazy {
    domains = [
      domain,
      node['fqdn']
    ]
    Chef::Log.info("Certificate domains: #{domains}")
    domains
  }
  action [:create, :organize]
  not_if { ::File.exist?('/etc/ssl/postgresql/public.crt') }
end

# Create log directory
directory node['postgresql_rhel']['log_directory'] do
  owner node['postgresql_rhel']['user']
  group node['postgresql_rhel']['group']
  mode '0755'
  recursive true
  action :create
end

if node['platform_family'] == 'rhel'
  execute 'Open ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=#{port}/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end

# Configure PostgreSQL using template
template '/var/lib/pgsql/14/data/postgresql.conf' do
  source 'postgresql.conf.erb'
  owner node['postgresql_rhel']['user']
  group node['postgresql_rhel']['group']
  mode '0600'
  variables(
    port: port,
    listen_addresses: node['postgresql_rhel']['listen_addresses'],
    max_connections: node['postgresql_rhel']['max_connections'],
    shared_buffers: node['postgresql_rhel']['shared_buffers'],
    effective_cache_size: node['postgresql_rhel']['effective_cache_size'],
    maintenance_work_mem: node['postgresql_rhel']['maintenance_work_mem'],
    checkpoint_completion_target: node['postgresql_rhel']['checkpoint_completion_target'],
    wal_buffers: node['postgresql_rhel']['wal_buffers'],
    default_statistics_target: node['postgresql_rhel']['default_statistics_target'],
    ssl: configure_ssl,
    ssl_cert_file: node['postgresql_rhel']['ssl_cert_file'],
    ssl_key_file: node['postgresql_rhel']['ssl_key_file'],
    ssl_ca_file: node['postgresql_rhel']['ssl_ca_file'],
    password_encryption: node['postgresql_rhel']['password_encryption'],
    log_destination: node['postgresql_rhel']['log_destination'],
    logging_collector: node['postgresql_rhel']['logging_collector'],
    log_directory: node['postgresql_rhel']['log_directory'],
    log_filename: node['postgresql_rhel']['log_filename'],
    log_file_mode: node['postgresql_rhel']['log_file_mode'],
    log_truncate_on_rotation: node['postgresql_rhel']['log_truncate_on_rotation'],
    log_rotation_age: node['postgresql_rhel']['log_rotation_age'],
    log_rotation_size: node['postgresql_rhel']['log_rotation_size'],
    log_min_messages: node['postgresql_rhel']['log_min_messages'],
    log_min_duration_statement: node['postgresql_rhel']['log_min_duration_statement'],
    log_connections: node['postgresql_rhel']['log_connections'],
    log_disconnections: node['postgresql_rhel']['log_disconnections'],
    log_duration: node['postgresql_rhel']['log_duration'],
    log_hostname: node['postgresql_rhel']['log_hostname'],
    log_line_prefix: node['postgresql_rhel']['log_line_prefix'],
    log_statement: node['postgresql_rhel']['log_statement'],
    log_timezone: node['postgresql_rhel']['log_timezone'],
    random_page_cost: node['postgresql_rhel']['random_page_cost'],
    effective_io_concurrency: node['postgresql_rhel']['effective_io_concurrency']
  )
  notifies :restart, "service[#{node['postgresql_rhel']['service_name']}]", :delayed
end

service node['postgresql_rhel']['service_name'] do
  action :restart
end

# Create admin user with full database access using createuser
bash 'create_admin_user' do
  code <<-EOH
    # Check if admin user exists and create/update if needed
    if ! sudo -u postgres psql -tAc "SELECT 1 FROM pg_roles WHERE rolname=#{admin_user_name}" | grep -q 1; then
        # User doesn't exist, create it
        sudo -u postgres createuser --superuser --createdb --createrole --login #{admin_user_name}
    fi
    # Set/update password
    sudo -u postgres psql -c "ALTER ROLE #{admin_user_name} WITH PASSWORD '#{admin_user_password}';"
  EOH
  sensitive true
end

# Create the application user using createuser
bash 'create_db_user' do
  code <<-EOH
    set -x
    # Check if db user exists and create/update if needed
    if ! sudo -u postgres psql -tAc "SELECT 1 FROM pg_roles WHERE rolname=#{db_user}" | grep -q 1; then
        # User doesn't exist, create it
        sudo -u postgres createuser --login #{db_user}
    fi
    # Set/update password
    sudo -u postgres psql -c "ALTER ROLE #{db_user} WITH PASSWORD '#{db_user_password}';"
  EOH
  sensitive false
  live_stream true
end

# Create the application database using SQL
bash 'create_database' do
  code <<-EOH
    # Check if database exists and create if it doesn't
    if ! sudo -u postgres psql -lqt | cut -d \\| -f 1 | grep -qw #{database_name}; then
        sudo -u postgres createdb -O #{db_user} #{database_name}
    fi
  EOH
  sensitive true
end

# Configure pg_hba.conf for authentication
template '/var/lib/pgsql/14/data/pg_hba.conf' do
  source 'pg_hba.conf.erb'
  owner node['postgresql_rhel']['user']
  group node['postgresql_rhel']['group']
  mode '0600'
  variables(
    configure_ssl: configure_ssl,
    admin_user_name: admin_user_name,
    db_user: db_user
  )
  notifies :restart, "service[#{node['postgresql_rhel']['service_name']}]", :delayed
end
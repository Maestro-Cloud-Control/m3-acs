#
# Cookbook:: postgresql
# Recipe:: install_postgresql
#
# Copyright:: 2025, The Authors, All Rights Reserved.

version = node['metadata']['postgresql_patroni_cluster']['postgresql_version'] || '14'
node.override['postgresql']['version'] = version

if node['metadata'] && node['metadata']['postgresql'] && node['metadata']['postgresql']['enable_audit'] == 'true'
  node.override['postgresql']['pgaudit']['enabled'] = true
end

if node['metadata']['postgresql_patroni_cluster']['postgresql_version'].to_i >= 15
  node.override['postgresql']['log_destination'] = 'jsonlog'
end

case node['platform_family']
when 'debian', 'ubuntu'
  node.override['postgresql']['pgsql_dir'] = '/var/lib/postgresql'
  node.override['postgresql']['data_dir'] = "/var/lib/postgresql/#{version}/main"
  node.override['postgresql']['conf_dir'] = "/var/lib/postgresql/#{version}/main"
  node.override['postgresql']['service_name'] = "postgresql@#{version}-main"
  node.override['postgresql']['bin_dir'] = "/usr/lib/postgresql/#{version}/bin"
when 'rhel', 'fedora'
  node.override['postgresql']['pgsql_dir'] = '/var/lib/pgsql'
  node.override['postgresql']['data_dir'] = "/var/lib/pgsql/#{version}/data"
  node.override['postgresql']['conf_dir'] = "/var/lib/pgsql/#{version}/data"
  node.override['postgresql']['service_name'] = "postgresql-#{version}"
  node.override['postgresql']['bin_dir'] = "/usr/pgsql-#{version}/bin"
end

# Create postgres group
group node['postgresql']['group'] do
  system true
  action :create
end

# Create postgres user
user node['postgresql']['user'] do
  comment 'PostgreSQL Server'
  group node['postgresql']['group']
  system true
  shell '/bin/bash'
  home node['postgresql']['pgsql_dir']
  action :create
end

directory node['postgresql']['log_directory'] do
  owner node['postgresql']['user']
  group node['postgresql']['group']
  mode '0755'
  recursive true
  action :create
end

if node['metadata']['postgresql_patroni_cluster']['add_data_volume'] == 'true'
  mount_path node['postgresql']['pgsql_dir'] do
    device node['postgresql']['data_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['postgresql']['user']
    group node['postgresql']['group']
    action :mount
  end

  mount_path node['postgresql']['wal_dir'] do
    device node['postgresql']['wal_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['postgresql']['user']
    group node['postgresql']['group']
    success_attribute true
    action :mount
  end
end

# Create audit log directory for pg_audit
if node['postgresql']['pgaudit']['enabled']
  directory node['postgresql']['pgaudit']['log_directory'] do
    owner node['postgresql']['user']
    group node['postgresql']['group']
    mode '0755'
    recursive true
    action :create
  end
end

case node['platform_family']
  when 'rhel', 'fedora'
    # Add PostgreSQL repository for selected version
  yum_repository "PostgreSQL #{version}" do
    repositoryid "pgdg#{version}"
    description "PostgreSQL #{version} Repository"
    baseurl "https://download.postgresql.org/pub/repos/yum/#{version}/redhat/rhel-$releasever-$basearch"
    gpgcheck true
    gpgkey 'https://download.postgresql.org/pub/repos/yum/keys/PGDG-RPM-GPG-KEY-RHEL'
    enabled true
    action :create
  end

  # Disable the default PostgreSQL module (RHEL/CentOS AppStream)
  execute 'disable PostgreSQL module' do
    command 'dnf module disable -y postgresql'
    not_if 'dnf module list postgresql | grep -q disabled'
    ignore_failure true
    live_stream true
  end

  remote_file '/tmp/libicu.rpm' do
    source node['postgresql']['libicu_url']
    action :create
  end

  dnf_package 'libicu' do
    source '/tmp/libicu.rpm'
    action :install
  end

  # Install PostgreSQL server and client (versioned packages)
  package ["postgresql#{version}-server", "postgresql#{version}", "postgresql#{version}-contrib", "postgresql-#{version}-pgaudit", "postgresql-#{version}-pgauditlogtofile"] do
    action :install
  end

when 'debian', 'ubuntu'
  apt_update 'update' do
    action :update
  end

  # Create config directory to prevent auto-initialization during package install
  directory '/etc/postgresql-common/' do
    owner 'root'
    group 'root'
    mode '0755'
    recursive true
    action :create
  end

  # Prevent automatic cluster initialization
  file '/etc/postgresql-common/createcluster.conf' do
    content "create_main_cluster = off\n"
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end

  apt_repository 'postgresql' do
    uri 'http://apt.postgresql.org/pub/repos/apt/'
    components ["main"]
    distribution "#{node['lsb']['codename']}-pgdg"
    key 'https://www.postgresql.org/media/keys/ACCC4CF8.asc'
    action :add
  end

  package ["postgresql-#{version}", "postgresql-client-#{version}", "postgresql-#{version}-pgaudit", "postgresql-#{version}-pgauditlogtofile"] do
    action :install
  end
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

# Populate haproxy data from cluster_data resource
ruby_block 'populate_haproxy_cluster_data' do
  block do
    cluster_nodes = node.run_state['ppc_cluster_nodes']

    # Build haproxy members list from nodes where hostname contains 'postgresql'
    haproxy_nodes = cluster_nodes.select { |n| n['node_id'] =~ /haproxy/i }.map do |n|
      node_hostname = n['hostname']
      node_domain = n['domain'] || domain
      "#{node_hostname}.#{node_domain}"
    end

    node.run_state['haproxy_nodes'] = haproxy_nodes
  end
  action :run
end

if configure_ssl
  if use_pki_cert
    # Use Vault PKI for certificates
    ruby_block 'Retrieve Vault PKI credentials for PPC' do
      block do
        extend Eporch2::Helpers
        vault_details = find_vault_pki_service(vault_service_name)
        node.run_state['vault_pki_token'] = vault_details[:token]
        node.run_state['vault_pki_url'] = vault_details[:url]
        Chef::Log.info("Using Vault PKI server at #{vault_details[:url]}")
      end
      action :run
    end

    # Retrieve PostgreSQL mTLS certificate from Vault PKI
    vault_certificates "#{hostname}.#{domain}" do
      certificate_type 'mtls'
      disable_common_name true
      alt_names lazy { ["#{hostname}.#{domain}", "patroni", "replicator", "postgres", "localhost", "metricbeat"] + node.run_state['haproxy_nodes'] }
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      output_dir node['postgresql']['certs_dir']
      cert_filename 'server.crt'
      key_filename 'server.key'
      ca_filename 'ca.crt'
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0600'
      action :create
    end

    # Retrieve PostgreSQL mTLS certificate from Vault PKI
    vault_certificates "postgresql-replication-#{hostname}.#{domain}" do
      certificate_type 'mtls'
      fqdn "replicator"
      alt_names ["replicator"]
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      output_dir node['postgresql']['certs_dir']
      cert_filename 'replicator.crt'
      key_filename 'replicator.key'
      ca_filename 'ca.crt'
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0600'
      action :create
    end

    # Retrieve PostgreSQL mTLS certificate for postgres user from Vault PKI
    vault_certificates "postgresql-client-postgres-#{hostname}.#{domain}" do
      certificate_type 'mtls'
      fqdn "postgres"
      alt_names ["postgres"]
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      output_dir node['postgresql']['certs_dir']
      cert_filename 'postgres.crt'
      key_filename 'postgres.key'
      ca_filename 'ca.crt'
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0600'
      action :create
    end

    # Retrieve PostgreSQL mTLS certificate for admin user from Vault PKI
    vault_certificates "postgresql-client-#{admin_user_name}-#{hostname}.#{domain}}" do
      certificate_type 'mtls'
      fqdn admin_user_name
      alt_names [admin_user_name]
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      output_dir node['postgresql']['certs_dir']
      cert_filename "#{admin_user_name}.crt"
      key_filename "#{admin_user_name}.key"
      ca_filename 'ca.crt'
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0600'
      action :create
      only_if { node_id == 'psql1' } # Only create admin client cert on first node to avoid duplicates in Vault PKI
    end
  else
    # Use ssl_certs resource for self-signed certificates
    ssl_certs 'ppc_cluster_ca' do
      ca_name 'PostgreSQL Patroni Cluster Root CA'
      output_dir node['postgresql']['certs_dir']
      cluster true
      ca_node_id "etcd1"
      node_id node_id
      unique_id unique_id
      role_name 'postgresql_patroni_cluster'
      key_size 4096
      validity_days 3650
      organization 'PostgreSQL Patroni Cluster'
      ca_cert_filename 'ca.crt'
      ca_key_filename 'ca.key'
      owner node['postgresql']['user']
      group node['postgresql']['group']
      action :create_ca
    end

    # Generate PostgreSQL server certificate with SANs
    ssl_certs 'postgresql_server_cert' do
      output_dir node['postgresql']['certs_dir']
      ca_node_id "etcd1"
      common_name ""
      san_dns lazy { ["postgresql.#{domain}", "#{hostname}.#{domain}", "patroni", "replicator", "postgres", "localhost", "metricbeat" ] + node.run_state['haproxy_nodes'] }
      san_ip []
      cert_name 'server'
      cert_validity_days 3650
      owner node['postgresql']['user']
      group node['postgresql']['group']
      action :generate_cert
    end

    # Generate PostgreSQL replicator certificate with SANs
    ssl_certs 'postgresql_replication_cert' do
      output_dir node['postgresql']['certs_dir']
      ca_node_id "etcd1"
      common_name "replicator"
      san_dns ["replicator"]
      san_ip []
      cert_name 'replicator'
      cert_validity_days 3650
      owner node['postgresql']['user']
      group node['postgresql']['group']
      action :generate_cert
    end

    # Generate PostgreSQL client certificate for postgres user with SANs
    ssl_certs 'postgresql_postgres_client_cert' do
      output_dir node['postgresql']['certs_dir']
      ca_node_id "etcd1"
      common_name "postgres"
      san_dns ["postgres"]
      san_ip []
      cert_name 'postgres'
      cert_validity_days 3650
      owner node['postgresql']['user']
      group node['postgresql']['group']
      action :generate_cert
    end

    # Generate PostgreSQL client certificate for admin user with SANs
    ssl_certs 'postgresql_admin_client_cert' do
      output_dir node['postgresql']['certs_dir']
      ca_node_id "etcd1"
      common_name admin_user_name
      san_dns [admin_user_name]
      san_ip []
      cert_name admin_user_name
      cert_validity_days 3650
      owner node['postgresql']['user']
      group node['postgresql']['group']
      action :generate_cert
      only_if { node_id == 'psql1' } # Only create admin client cert on first node to avoid duplicates in self-signed certs
    end
  end

  # Create patroni certs directory
  directory node['patroni']['certs_dir'] do
    owner node['patroni']['user']
    group node['patroni']['group']
    mode '0700'
    recursive true
    action :create
  end

  # Create symlinks from patroni certs dir to postgresql certs
  link "#{node['patroni']['certs_dir']}/ca.crt" do
    to "#{node['postgresql']['certs_dir']}/ca.crt"
    owner node['patroni']['user']
    group node['patroni']['group']
    action :create
  end

  link "#{node['patroni']['certs_dir']}/server.crt" do
    to "#{node['postgresql']['certs_dir']}/server.crt"
    owner node['patroni']['user']
    group node['patroni']['group']
    action :create
  end

  link "#{node['patroni']['certs_dir']}/server.key" do
    to "#{node['postgresql']['certs_dir']}/server.key"
    owner node['patroni']['user']
    group node['patroni']['group']
    action :create
  end

  link "#{node['patroni']['certs_dir']}/postgres.crt" do
    to "#{node['postgresql']['certs_dir']}/postgres.crt"
    owner node['patroni']['user']
    group node['patroni']['group']
    action :create
  end

  link "#{node['patroni']['certs_dir']}/postgres.key" do
    to "#{node['postgresql']['certs_dir']}/postgres.key"
    owner node['patroni']['user']
    group node['patroni']['group']
    action :create
  end

  link "#{node['patroni']['certs_dir']}/replicator.crt" do
    to "#{node['postgresql']['certs_dir']}/replicator.crt"
    owner node['patroni']['user']
    group node['patroni']['group']
    action :create
  end

  link "#{node['patroni']['certs_dir']}/replicator.key" do
    to "#{node['postgresql']['certs_dir']}/replicator.key"
    owner node['patroni']['user']
    group node['patroni']['group']
    action :create
  end
end

if node['platform_family'] == 'rhel'
  execute 'Open PostgreSQL port in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=5432/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end

# Convert admin user key to DER format (must be a proper resource, not nested in ruby_block)
execute "convert_#{admin_user_name}_key_to_der" do
  command "openssl rsa -in #{node['postgresql']['certs_dir']}/#{admin_user_name}.key -outform DER -out #{node['postgresql']['certs_dir']}/#{admin_user_name}.der"
  not_if { ::File.exist?("#{node['postgresql']['certs_dir']}/#{admin_user_name}.der") }
  only_if { configure_ssl && node_id == 'psql1' }
  action :run
end

# Build service_secret hash at converge time so cert files written earlier in this
# run are already present on disk when we read and base64-encode them.
ruby_block 'build postgresql service_secret' do
  block do
    require 'base64'
    require 'json'

    address = node.run_state['haproxy_nodes'].sort.first || "#{hostname}.#{domain}"
    admin_user_name = node['metadata']['postgresql_patroni_cluster']['admin_user_name']
    admin_user_password = node['metadata']['postgresql_patroni_cluster']['admin_user_password']
    database_name = node['metadata']['postgresql_patroni_cluster']['database_name']

    secrets = {
      'address'      => "#{address}",
      'address_port' => "#{address}:5432",
      'port'         => "5432",
      'username'     => admin_user_name,
      'password'     => admin_user_password,
      'db_name'      => database_name,
    }

    if configure_ssl
      ca_pem   = ::File.read("#{node['postgresql']['certs_dir']}/server.crt")
      cert_pem = ::File.read("#{node['postgresql']['certs_dir']}/#{admin_user_name}.crt")
      key_pem  = ::File.read("#{node['postgresql']['certs_dir']}/#{admin_user_name}.key")
      key_path = "#{node['postgresql']['certs_dir']}/#{admin_user_name}.key"

      pkcs8_cmd = Mixlib::ShellOut.new("openssl pkcs8 -topk8 -nocrypt -outform DER -in #{key_path}")
      pkcs8_cmd.run_command
      pkcs8_cmd.error!
      key_der_pkcs8 = pkcs8_cmd.stdout
       
      secrets['cacert']  = Base64.strict_encode64(ca_pem)
      secrets['cert']    = Base64.strict_encode64(cert_pem)
      secrets['key']     = Base64.strict_encode64(key_pem)
      secrets['key_der'] = Base64.strict_encode64(key_der_pkcs8)
    end
    node.run_state['postgresql_service_secret'] = secrets
  end
  only_if { node_id == 'psql1' }
end

file '/etc/cinc/service_secret.json' do
  owner     'root'
  group     'root'
  mode      '0600'
  sensitive true
  content   lazy { JSON.pretty_generate(node.run_state['postgresql_service_secret']) }
  action    :create
  only_if { node_id == 'psql1' }
end
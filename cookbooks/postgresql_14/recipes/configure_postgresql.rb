#
# Cookbook:: postgresql_cluster
# Recipe:: configure_master
#
# Copyright:: 2025, The Authors, All Rights Reserved.

unique_id = node['metadata']['postgresql']['unique_id']
port = node['metadata']['postgresql']['port']
hostname = node['metadata']['postgresql']['hostname']
domain = node['metadata']['postgresql']['domain']
configure_ssl = node['metadata']['postgresql']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['postgresql']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['postgresql']['vault_service_name']
admin_user_name = node['metadata']['postgresql']['admin_user_name']
admin_user_password = node['metadata']['postgresql']['admin_user_password']
database_name = node['metadata']['postgresql']['db_name']

if node['metadata'] && node['metadata']['postgresql'] && node['metadata']['postgresql']['enable_audit'] == 'true'
  node.override['postgresql']['pgaudit']['enabled'] = true
end

if node['metadata']['postgresql']['postgresql_version'].to_i >= 15
  node.override['postgresql']['log_destination'] = 'jsonlog'
end

[
  node['postgresql']['data_dir'],
  node['postgresql']['wal_dir'],
  node['postgresql']['conf_dir']
].each do |dir|
  directory dir do
    owner node['postgresql']['user']
    group node['postgresql']['group']
    mode '0700'
    action :create
    recursive true
  end
end

directory node['postgresql']['log_directory'] do
  owner node['postgresql']['user']
  group node['postgresql']['group']
  mode '0755'
  recursive true
  action :create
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

execute 'Initialize PostgreSQL data directory' do
  command <<-EOF
    #{node['postgresql']['bin_dir']}/initdb -D #{node['postgresql']['data_dir']}
  EOF
  user node['postgresql']['user']
  live_stream true
  # only_if { %w[rhel fedora].include?(node['platform_family']) && Dir.exist?(node['postgresql']['data_dir']) && Dir.empty?(node['postgresql']['data_dir']) }
  only_if { Dir.exist?(node['postgresql']['data_dir']) && Dir.empty?(node['postgresql']['data_dir']) }
end

execute 'move_pg_wal_to_wal_dir' do
  command <<-EOF
    mv #{node['postgresql']['data_dir']}/pg_wal #{node['postgresql']['wal_dir']}/pg_wal
    ln -s #{node['postgresql']['wal_dir']}/pg_wal #{node['postgresql']['data_dir']}/pg_wal
    chown -R #{node['postgresql']['user']}:#{node['postgresql']['group']} #{node['postgresql']['wal_dir']}/pg_wal
    chmod -R 0700 #{node['postgresql']['wal_dir']}/pg_wal
  EOF
  only_if { Dir.exist?("#{node['postgresql']['data_dir']}/pg_wal") && !Dir.empty?("#{node['postgresql']['data_dir']}/pg_wal") }
  not_if { ::File.symlink?("#{node['postgresql']['data_dir']}/pg_wal") }
end

# SSL Certificate generation
log "Configuring SSL certificates on node"

if configure_ssl 
  if use_pki_cert
    ruby_block 'Retrieve Vault PKI credentials' do
      block do
        extend Eporch2::Helpers
        vault_details = find_vault_pki_service(vault_service_name)
        node.run_state['vault_pki_token'] = vault_details[:token]
        node.run_state['vault_pki_url'] = vault_details[:url]
        Chef::Log.info("Using Vault PKI server at #{vault_details[:url]}")
      end
      action :run
    end

    directory node['postgresql']['certs_dir'] + '/CAs' do  
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0700'
      recursive true
      action :create
    end

    # Retrieve PostgreSQL mTLS certificates from Vault PKI
    vault_certificates "#{hostname}.#{domain}" do
      certificate_type 'mtls'
      fqdn "#{hostname}.#{domain}"
      alt_names ["#{hostname}.#{domain}"]
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      output_dir node['postgresql']['certs_dir']
      cert_filename 'public.crt'
      key_filename 'private.key'
      ca_filename 'CAs/public.crt'
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0600'
    end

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
    end
  else
    certs node['postgresql']['certs_dir'] do
      ca_common_name 'PostgreSQL Root CA'
      server_common_name 'PostgreSQL Server Certificate'
      client_common_name 'PostgreSQL Client Certificate'
      key_size 2048
      ca_validity_days 3650
      cert_validity_days 3650
      owner node['postgresql']['user']
      group node['postgresql']['group']
      domain domain
      san_dns domain.include?(',') ? domain.split(',') : ["#{hostname}.#{domain}", "postgresql.#{domain}", node['fqdn']]
      action [:create, :organize]
      not_if { ::File.exist?("#{node['postgresql']['certs_dir']}/public.crt") }
    end
  end
end

# Configure PostgreSQL settings
template "#{node['postgresql']['conf_dir']}/postgresql.conf" do
  source 'postgresql.conf.erb'
  variables({
    data_directory: node['postgresql']['data_dir'],
    hba_file: node['postgresql']['conf_dir'] + '/pg_hba.conf',
    ident_file: node['postgresql']['conf_dir'] + '/pg_ident.conf',
    pid_file: node['postgresql']['pid_path'],
    listen_addresses: node['postgresql']['listen_addresses'],
    port: port,
    max_connections: node['postgresql']['max_connections'],
    wal_level: node['postgresql']['wal_level'],
    max_wal_senders: node['postgresql']['max_wal_senders'],
    max_replication_slots: node['postgresql']['max_replication_slots'],
    hot_standby: node['postgresql']['hot_standby'],
    hot_standby_feedback: node['postgresql']['hot_standby_feedback'],
    shared_buffers: node['postgresql']['shared_buffers'],
    effective_cache_size: node['postgresql']['effective_cache_size'],
    maintenance_work_mem: node['postgresql']['maintenance_work_mem'],
    checkpoint_completion_target: node['postgresql']['checkpoint_completion_target'],
    wal_buffers: node['postgresql']['wal_buffers'],
    default_statistics_target: node['postgresql']['default_statistics_target'],
    random_page_cost: node['postgresql']['random_page_cost'],
    effective_io_concurrency: node['postgresql']['effective_io_concurrency'],
    password_encryption: node['postgresql']['password_encryption'],
    ssl: configure_ssl ? 'on' : 'off',
    ssl_cert_file: configure_ssl ? node['postgresql']['ssl_cert_file'] : nil,
    ssl_key_file: configure_ssl ? node['postgresql']['ssl_key_file'] : nil,
    ssl_ca_file: configure_ssl ? node['postgresql']['ssl_ca_file'] : nil,
    log_destination: node['postgresql']['log_destination'],
    logging_collector: node['postgresql']['logging_collector'],
    log_directory: node['postgresql']['log_directory'],
    log_filename: node['postgresql']['log_filename'],
    log_file_mode: node['postgresql']['log_file_mode'],
    log_rotation_age: node['postgresql']['log_rotation_age'],
    log_min_duration_statement: node['postgresql']['log_min_duration_statement'],
    log_connections: node['postgresql']['log_connections'],
    log_disconnections: node['postgresql']['log_disconnections'],
    shared_preload_libraries: node['postgresql']['shared_preload_libraries'],
    pgaudit_enabled: node['postgresql']['pgaudit']['enabled'],
    pgaudit_log: node['postgresql']['pgaudit']['log'],
    pgaudit_log_format: node['postgresql']['pgaudit']['log_format'],
    pgaudit_log_catalog: node['postgresql']['pgaudit']['log_catalog'],
    pgaudit_log_level: node['postgresql']['pgaudit']['log_level'],
    pgaudit_log_relation: node['postgresql']['pgaudit']['log_relation'],
    pgaudit_log_statement_once: node['postgresql']['pgaudit']['log_statement_once'],
    pgaudit_log_directory: node['postgresql']['pgaudit']['log_directory'],
    pgaudit_log_filename: node['postgresql']['pgaudit']['log_filename'],
    pgaudit_log_rotation_age: node['postgresql']['pgaudit']['log_rotation_age'],
    pgaudit_log_rotation_size: node['postgresql']['pgaudit']['log_rotation_size'],
    pgaudit_log_truncate_on_rotation: node['postgresql']['pgaudit']['log_truncate_on_rotation']
  })
  owner node['postgresql']['user']
  group node['postgresql']['group']
  mode '0644'
  sensitive true
  action :create
end

# Create runtime directory for PostgreSQL
directory '/run/postgresql' do
  owner node['postgresql']['user']
  group node['postgresql']['group']
  mode '2775'
  recursive true
  action :create
end

execute "Fix permissions on data and wal directories" do
  command <<-EOF
    chown -R #{node['postgresql']['user']}:#{node['postgresql']['group']} #{node['postgresql']['data_dir']}
    chown -R #{node['postgresql']['user']}:#{node['postgresql']['group']} #{node['postgresql']['wal_dir']}
    chown -R #{node['postgresql']['user']}:#{node['postgresql']['group']} #{node['postgresql']['log_directory']}
    chmod 2775 /run/postgresql
  EOF
  action :run
end

# Fix AppArmor for Ubuntu systems
execute 'Disable AppArmor for PostgreSQL' do
  command <<-EOF
    if [ -f /etc/apparmor.d/usr.lib.postgresql.* ]; then
      ln -sf /etc/apparmor.d/usr.lib.postgresql.* /etc/apparmor.d/disable/ 2>/dev/null || true
      apparmor_parser -R /etc/apparmor.d/usr.lib.postgresql.* 2>/dev/null || true
      systemctl reload apparmor 2>/dev/null || true
    fi
  EOF
  action :run
  only_if { %w[debian ubuntu].include?(node['platform_family']) }
end

# Restore security context for RHEL-based systems
execute 'Restore security context' do
  command <<-EOF
    restorecon -R #{node['postgresql']['data_dir']}
    semanage fcontext -a -t postgresql_db_t "#{node['postgresql']['wal_dir']}(/.*)?" 2>/dev/null || true
    restorecon -R #{node['postgresql']['wal_dir']}
    semanage fcontext -a -t postgresql_var_run_t "/run/postgresql(/.*)?" 2>/dev/null || true
    restorecon -R /run/postgresql
  EOF
  action :run
  only_if { %w[rhel fedora].include?(node['platform_family']) }
end

# Allow PostgreSQL port through firewall on RHEL-based systems
execute 'Allow PostgreSQL port through firewall' do
  command <<-EOF
    firewall-cmd --permanent --add-port=#{port}/tcp
    firewall-cmd --reload
  EOF
  action :run
  only_if { %w[rhel fedora].include?(node['platform_family']) }
  only_if 'command -v firewall-cmd'
end

# Fix systemd service file for Ubuntu/Debian
if %w[debian ubuntu].include?(node['platform_family'])
  directory "/etc/postgresql/#{node['postgresql']['version']}/main" do
    owner node['postgresql']['user']
    group node['postgresql']['group']
    recursive true
    action :create
  end

  link "/etc/postgresql/#{node['postgresql']['version']}/main/postgresql.conf" do
    to "#{node['postgresql']['conf_dir']}/postgresql.conf"
    owner node['postgresql']['user']
    group node['postgresql']['group']
    action :create
  end

  directory '/etc/systemd/system/postgresql@.service.d' do
    owner 'root'
    group 'root'
    mode '0755'
    recursive true
    action :create
  end

  file '/etc/systemd/system/postgresql@.service.d/override.conf' do
    content <<-OVERRIDE
[Service]
TimeoutStartSec=300
PIDFile=/run/postgresql/%i.pid
    OVERRIDE
    owner 'root'
    group 'root'
    mode '0644'
    action :create
    notifies :run, 'execute[systemctl daemon-reload postgresql]', :immediately
  end

  execute 'systemctl daemon-reload postgresql' do
    command 'systemctl daemon-reload'
    action :nothing
  end
end

hba_file = node['postgresql']['hba_file']
connection_type = configure_ssl ? 'hostssl' : 'host'
auth_options = configure_ssl ? 'clientcert=verify-ca' : ''


# Update /etc/hosts with cluster nodes
execute 'Add host based auth entries' do
  command <<-EOF
    echo '#{connection_type} all all 0.0.0.0/0 scram-sha-256 #{auth_options}' >> #{node['postgresql']['conf_dir']}/pg_hba.conf
  EOF
  not_if "grep -q '#{connection_type} all all' #{node['postgresql']['conf_dir']}/pg_hba.conf"
end

service node['postgresql']['service_name'] do
  action :start
end

# Create users and database using psql commands
execute 'create_admin_user' do
  command "#{node['postgresql']['bin_dir']}/psql -c \"CREATE USER \\\"#{admin_user_name}\\\" WITH SUPERUSER CREATEDB CREATEROLE LOGIN PASSWORD '#{admin_user_password}';\""
  user node['postgresql']['user']
  sensitive true
  not_if "#{node['postgresql']['bin_dir']}/psql -t -c \"SELECT 1 FROM pg_roles WHERE rolname='#{admin_user_name}'\" | grep -q 1", :user => node['postgresql']['user'], :environment => {'PGDATA' => node['postgresql']['data_dir']}
end

execute 'install_pgaudit_in_template1' do
  command "#{node['postgresql']['bin_dir']}/psql -d template1 -c 'CREATE EXTENSION IF NOT EXISTS pgaudit;'"
  user node['postgresql']['user']
  live_stream true
  not_if "#{node['postgresql']['bin_dir']}/psql -d template1 -tAc \"SELECT 1 FROM pg_extension WHERE extname='pgaudit'\" | grep -q 1", user: node['postgresql']['user']
end

execute 'install_pgauditlogtofile_in_template1' do
  command "#{node['postgresql']['bin_dir']}/psql -d template1 -c 'CREATE EXTENSION IF NOT EXISTS pgauditlogtofile;'"
  user node['postgresql']['user']
  live_stream true
  not_if "#{node['postgresql']['bin_dir']}/psql -d template1 -tAc \"SELECT 1 FROM pg_extension WHERE extname='pgauditlogtofile'\" | grep -q 1", user: node['postgresql']['user']
end

execute 'create_database' do
  command "#{node['postgresql']['bin_dir']}/psql -c \"CREATE DATABASE \\\"#{database_name}\\\";\""
  user node['postgresql']['user']
  live_stream true
  not_if "#{node['postgresql']['bin_dir']}/psql -t -c \"SELECT 1 FROM pg_database WHERE datname='#{database_name}'\" | grep -q 1", :user => node['postgresql']['user'], :environment => {'PGDATA' => node['postgresql']['data_dir']}
end


# Build service_secret hash at converge time so cert files written earlier in this
# run are already present on disk when we read and base64-encode them.
ruby_block 'build postgresql service_secret' do
  block do
    require 'base64'
    require 'openssl'
    require 'json'

    secrets = {
      'address'      => "#{hostname}.#{domain}",
      'address_port' => "#{hostname}.#{domain}:#{port}",
      'port'         => port.to_s,
      'username'     => admin_user_name,
      'password'     => admin_user_password,
      'db_name'      => database_name,
    }

    if configure_ssl
      ca_pem   = ::File.read("#{node['postgresql']['certs_dir']}/CAs/public.crt")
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
end

file '/etc/cinc/service_secret.json' do
  owner     'root'
  group     'root'
  mode      '0600'
  sensitive true
  content   lazy { JSON.pretty_generate(node.run_state['postgresql_service_secret']) }
  action    :create
end
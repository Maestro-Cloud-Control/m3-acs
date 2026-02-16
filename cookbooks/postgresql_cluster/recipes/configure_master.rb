#
# Cookbook:: postgresql_cluster
# Recipe:: configure_master
#
# Copyright:: 2025, The Authors, All Rights Reserved.

node_id = node['metadata']['postgresql_cluster']['node_id']
unique_id = node['metadata']['postgresql_cluster']['unique_id']
domain = node['metadata']['postgresql_cluster']['domain']
configure_ssl = node['metadata']['postgresql_cluster']['configure_ssl'] == 'true'
admin_user_name = node['metadata']['postgresql_cluster']['admin_user_name']
admin_user_password = node['metadata']['postgresql_cluster']['admin_user_password']
replication_password = node['metadata']['postgresql_cluster']['replication_password']
data_directory = node['metadata']['postgresql_cluster']['add_data_volume'] == 'true' ? node['postgresql']['mount_data_path'] : node['postgresql']['data_dir']
if node['platform_family'] == 'rhel' || node['platform_family'] == 'fedora'
  node.normal['postgresql']['config_dir'] = data_directory
  node.normal['postgresql']['hba_file'] = "#{data_directory}/pg_hba.conf"
  node.normal['postgresql']['ident_file'] = "#{data_directory}/pg_ident.conf"
  node.normal['postgresql']['pid_file'] = "#{data_directory}/postmaster.pid"
end
node.normal['shared']['replica_access'] = 'false'
node.normal['shared']['cert_ready'] = 'false'
node.save

if node['metadata']['postgresql_cluster']['add_data_volume'] == 'true'
  include_recipe 'postgresql_cluster::mount_add_volume'

  case node['platform_family']
  when 'rhel', 'fedora'
    execute 'initialize_postgresql_data_directory' do
      command "#{node['postgresql']['bin_dir']}/initdb -D #{data_directory}"
      user node['postgresql']['user']
      live_stream true
      only_if { Dir.empty?(data_directory) }
    end

    execute 'replace pg_data' do
      command <<-EOF
        sed -i 's|^Environment=.*|Environment=PGDATA=#{data_directory}|' /usr/lib/systemd/system/postgresql-14.service
        systemctl daemon-reload
      EOF
      not_if "grep -q 'Environment=PGDATA=#{data_directory}' /usr/lib/systemd/system/postgresql-14.service"
    end

  when 'ubuntu', 'debian' 
    execute 'initialize_postgresql_data_directory' do
      command "#{node['postgresql']['bin_dir']}/initdb -D #{data_directory}"
      user node['postgresql']['user']
      only_if { Dir.empty?(data_directory) }
    end
  end
end

log "Configuring PostgreSQL master node postgresql#{node_id}.#{domain} DBG2"

# Wait for all 3 PostgreSQL cluster nodes and collect their information
ruby_block 'Wait for all PostgreSQL cluster nodes...' do
  block do
    cluster_info = wait_for_cluster_nodes(unique_id, domain)
    store_cluster_info(cluster_info)
    
    # Build hosts entries for all nodes
    ip_list = build_hosts_entries(cluster_info)
    node.run_state['new_hosts'] = ip_list
  end
end

# Update /etc/hosts with PostgreSQL cluster nodes if domain is not provided
file '/etc/hosts' do
  content lazy {
    hosts_content = ::File.read('/etc/hosts')
    ip_list = node.run_state['new_hosts']
    hosts_content = hosts_content.gsub(/^.*postgresql[123].*$/,'')
    hosts_content + "\n# PostgreSQL cluster nodes\n" + ip_list + "\n"
  }
  owner 'root'
  group 'root'
  mode '0644'
  action :create
  not_if { ::File.read('/etc/hosts').include?('PostgreSQL cluster nodes') }
end

# SSL Certificate generation and sharing (only on master node)
if configure_ssl
  log "Configuring SSL certificates on master node"

  # Generate certificates using postgresql_cluster_certs resource with lazy domain collection
  postgresql_cluster_certs '/etc/ssl/postgresql' do
    ca_common_name 'PostgreSQL Cluster Root CA'
    server_common_name node['fqdn']
    client_common_name 'PostgreSQL Cluster Client Certificate'
    key_size 2048
    ca_validity_days 3650
    cert_validity_days 365
    owner node['postgresql']['user']
    group node['postgresql']['group']
    domain domain
    san_dns lazy {
      domains = [
        node['postgresql_cluster']['master_dns'],
        node['postgresql_cluster']['replica1_dns'], 
        node['postgresql_cluster']['replica2_dns']
      ]
      Chef::Log.info("Certificate domains: #{domains}")
      domains
    }
    action [:create, :organize]
    not_if { ::File.exist?('/etc/ssl/postgresql/public.crt') }
  end

  # Store certificates in node attributes for sharing with replicas
  ruby_block 'Store certificates in node attributes' do
    block do
      node.normal['shared'] ||= {}
      node.normal['shared']['root_ca_crt'] = ::File.read('/etc/ssl/postgresql/CAs/public.crt')
      node.normal['shared']['server_key'] = ::File.read('/etc/ssl/postgresql/private.key')
      node.normal['shared']['server_crt'] = ::File.read('/etc/ssl/postgresql/public.crt')
      node.normal['shared']['client_key'] = ::File.read('/etc/ssl/postgresql/client/private.key')
      node.normal['shared']['client_crt'] = ::File.read('/etc/ssl/postgresql/client/public.crt')
      
      node.normal['shared']['cert_ready'] = 'true'
      node.save
    end
    only_if { ::File.exist?('/etc/ssl/postgresql/public.crt') }
  end

  # Copy certificates to PostgreSQL expected locations
  file node['postgresql']['ssl_cert_file'] do
    content lazy { ::File.read('/etc/ssl/postgresql/public.crt') }
    owner node['postgresql']['user']
    group node['postgresql']['group']
    mode '0644'
  end

  file node['postgresql']['ssl_key_file'] do
    content lazy { ::File.read('/etc/ssl/postgresql/private.key') }
    owner node['postgresql']['user']
    group node['postgresql']['group']
    mode '0600'
  end

  file node['postgresql']['ssl_ca_file'] do
    content lazy { ::File.read('/etc/ssl/postgresql/CAs/public.crt') }
    owner node['postgresql']['user']
    group node['postgresql']['group']
    mode '0644'
  end

  log "SSL certificates configured for postgresql#{node_id}.#{domain}"
  
  # Ensure certificates exist before configuration
  ruby_block 'verify_ssl_certificates_exist' do
    block do
      required_files = [
        node['postgresql']['ssl_cert_file'],
        node['postgresql']['ssl_key_file'],
        node['postgresql']['ssl_ca_file']
      ]
      
      required_files.each do |file_path|
        unless ::File.exist?(file_path)
          raise "Required SSL certificate file missing: #{file_path}"
        end
        Chef::Log.info("SSL certificate file verified: #{file_path}")
      end
    end
    action :run
  end
end

# Configure PostgreSQL master settings
template "#{node['postgresql']['config_dir']}/postgresql.conf" do
  source 'postgresql.conf.erb'
  variables({
    data_directory: data_directory,
    hba_file: node['postgresql']['hba_file'],
    ident_file: node['postgresql']['ident_file'],
    pid_file: node['postgresql']['pid_file'],
    listen_addresses: node['postgresql']['listen_addresses'],
    port: node['postgresql']['port'],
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
    log_truncate_on_rotation: node['postgresql']['log_truncate_on_rotation'],
    log_rotation_age: node['postgresql']['log_rotation_age'],
    log_rotation_size: node['postgresql']['log_rotation_size'],
    log_min_messages: node['postgresql']['log_min_messages'],
    log_min_duration_statement: node['postgresql']['log_min_duration_statement'],
    log_connections: node['postgresql']['log_connections'],
    log_disconnections: node['postgresql']['log_disconnections'],
    log_duration: node['postgresql']['log_duration'],
    log_hostname: node['postgresql']['log_hostname'],
    log_line_prefix: node['postgresql']['log_line_prefix'],
    log_statement: node['postgresql']['log_statement'],
    log_timezone: node['postgresql']['log_timezone']
  })
  owner node['postgresql']['user']
  group node['postgresql']['group']
  mode '0644'
  sensitive true
end


# Configure pg_hba.conf for replication access
ruby_block 'add_replication_entries_to_pg_hba' do
  block do
    hba_file = node['postgresql']['hba_file']
    connection_type = configure_ssl ? 'hostssl' : 'host'
    auth_options = configure_ssl ? 'clientcert=verify-ca' : ''
    # Build replication entries using cluster data
    entries = [
      "\n# PostgreSQL cluster replication access",
      "#{connection_type} replication replicator #{node['postgresql_cluster']['replica1_ip']}/32 scram-sha-256 #{auth_options}",
      "#{connection_type} replication replicator #{node['postgresql_cluster']['replica2_ip']}/32 scram-sha-256 #{auth_options}",
      "#{connection_type} all admin 0.0.0.0/0 scram-sha-256 #{auth_options}"
    ]
    
    # Append entries to pg_hba.conf
    ::File.open(hba_file, 'a') do |file|
      entries.each { |entry| file.puts entry }
    end
    
    Chef::Log.info("Added replication entries to pg_hba.conf")
  end
  only_if { ::File.exist?(node['postgresql']['hba_file']) && node['postgresql_cluster'] }
  not_if { ::File.read(node['postgresql']['hba_file']).include?('replication replicator') }
end

service node['postgresql']['service_name'] do
  action :restart
end

# Create users and database using psql commands
execute 'create_admin_user' do
  command "#{node['postgresql']['bin_dir']}/psql -c \"CREATE USER \\\"#{admin_user_name}\\\" WITH SUPERUSER CREATEDB CREATEROLE LOGIN PASSWORD '#{admin_user_password}'; COMMIT;\""
  user node['postgresql']['user']
  sensitive true
  not_if "#{node['postgresql']['bin_dir']}/psql -t -c \"SELECT 1 FROM pg_roles WHERE rolname='#{admin_user_name}'\" | grep -q 1", :user => node['postgresql']['user'], :environment => {'PGDATA' => data_directory}
end

execute 'create_replication_user' do
  command "#{node['postgresql']['bin_dir']}/psql -c \"CREATE USER replicator WITH REPLICATION LOGIN PASSWORD '#{replication_password}'; COMMIT;\""
  user node['postgresql']['user']
  sensitive true
  not_if "#{node['postgresql']['bin_dir']}/psql -t -c \"SELECT 1 FROM pg_roles WHERE rolname='replicator'\" | grep -q 1", :user => node['postgresql']['user'], :environment => {'PGDATA' => data_directory}
end

ruby_block 'Wait for all PostgreSQL replica nodes...' do
  block do
    # Wait for replica nodes to complete their backup setup
    timeout_counter = 0
    max_wait_time = 300 # 30 minutes

    loop do
      replica_nodes = search(:node, "roles:postgresql_cluster AND metadata_postgresql_cluster_unique_id:#{unique_id} AND postgresql_cluster_replica_backup_ready:true")
      
      if replica_nodes.length >= 2
        Chef::Log.info("All replica nodes are ready with backup setup completed")
        break
      end
      
      if timeout_counter >= max_wait_time
        Chef::Log.warn("Timeout waiting for replica nodes to complete backup setup")
        break
      end
      
      Chef::Log.info("Waiting for replica nodes to complete backup setup... (#{replica_nodes.length}/2 ready)")
      sleep 10
      timeout_counter += 10
    end
  end
end

chef_sleep 'Wait after finalizing master configuration' do 
  seconds 10
end

# Final service restart to ensure all configuration is loaded
service node['postgresql']['service_name'] do
  action :restart
end

# Signal that replica access will be ready soon
node.normal['shared']['replica_access'] = 'true'
node.save

log "PostgreSQL master configured successfully on postgresql#{node_id}.#{domain}"
log "Delayed PostgreSQL restart scheduled in 30 seconds to ensure full configuration reload"

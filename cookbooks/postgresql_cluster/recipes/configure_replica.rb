#
# Cookbook:: postgresql_cluster
# Recipe:: configure_replica
#
# Copyright:: 2025, The Authors, All Rights Reserved.

node_id = node['metadata']['postgresql_cluster']['node_id']
unique_id = node['metadata']['postgresql_cluster']['unique_id']
domain = node['metadata']['postgresql_cluster']['domain']
cluster_password = node['metadata']['postgresql_cluster']['cluster_password']
replication_password = node['metadata']['postgresql_cluster']['replication_password']
configure_ssl = node['metadata']['postgresql_cluster']['configure_ssl'] == 'true'
data_directory = node['metadata']['postgresql_cluster']['add_data_volume'] == 'true' ? node['postgresql']['mount_data_path'] : node['postgresql']['data_dir']
if node['platform_family'] == 'rhel' || node['platform_family'] == 'fedora'
  node.normal['postgresql']['config_dir'] = data_directory
  node.normal['postgresql']['hba_file'] = "#{data_directory}/pg_hba.conf"
  node.normal['postgresql']['ident_file'] = "#{data_directory}/pg_ident.conf"
  node.normal['postgresql']['pid_file'] = "#{data_directory}/postmaster.pid"
end

node.default['postgresql_cluster']['replica_ready'] = 'false'
node.save

if node['metadata']['postgresql_cluster']['add_data_volume'] == 'true'
  include_recipe 'postgresql_cluster::mount_add_volume'
  case node['platform_family']
  when 'rhel', 'fedora'
    execute 'replace pg_data' do
      command <<-EOF
        sed -i 's|^Environment=.*|Environment=PGDATA=#{data_directory}|' /usr/lib/systemd/system/postgresql-14.service
        systemctl daemon-reload
      EOF
      not_if "grep -q 'Environment=PGDATA=#{data_directory}' /usr/lib/systemd/system/postgresql-14.service"
    end
  end
end

# Wait for all 3 PostgreSQL cluster nodes and collect their information
ruby_block 'Wait for all PostgreSQL cluster nodes...' do
  block do
    cluster_info = wait_for_cluster_nodes(unique_id, domain)
    store_cluster_info(cluster_info)
    
    # Build hosts entries for all nodes
    ip_list = build_hosts_entries(cluster_info)
    node.run_state['new_hosts'] = ip_list
    
    # Set master host for use throughout the recipe
    node.run_state['master_host'] = cluster_info['master_dns']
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

# SSL Certificate retrieval from master (for replica nodes) - BEFORE base backup
if configure_ssl
  log "Retrieving SSL certificates from master node"
  
  # Wait for certificate generation on the master node
  ruby_block 'Wait for certificate generation on master node...' do
    block do
      require 'chef/search/query'
      query = Chef::Search::Query.new
      tries = 0
      cert_ready = nil
      until cert_ready == 'true' || tries >= 30
        search_result = query.search(:node, "roles:postgresql_cluster AND metadata_postgresql_cluster_unique_id:#{unique_id} AND shared_cert_ready:true AND metadata_postgresql_cluster_node_id:1")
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
      node.normal['shared']['server_key'] = master_node['shared']['server_key']
      node.normal['shared']['server_crt'] = master_node['shared']['server_crt']
      node.normal['shared']['client_key'] = master_node['shared']['client_key']
      node.normal['shared']['client_crt'] = master_node['shared']['client_crt']
      node.save
    end
    action :run
  end

  # Create certificate directories
  dirs = [
    '/etc/ssl/postgresql',
    '/etc/ssl/postgresql/CAs',
    '/etc/ssl/postgresql/client'
  ]

  dirs.each do |dir|
    directory dir do
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0755'
      recursive true
      action :create
    end
  end

  # Create certificate files from shared attributes
  file node['postgresql']['ssl_ca_file'] do
    content lazy { node['shared']['root_ca_crt'] }
    owner node['postgresql']['user']
    group node['postgresql']['group']
    mode '0644'
    action :create
  end

  file node['postgresql']['ssl_key_file'] do
    content lazy { node['shared']['server_key'] }
    owner node['postgresql']['user']
    group node['postgresql']['group']
    mode '0600'
    action :create
  end

  file node['postgresql']['ssl_cert_file'] do
    content lazy { node['shared']['server_crt'] }
    owner node['postgresql']['user']
    group node['postgresql']['group']
    mode '0644'
    action :create
  end

  file '/etc/ssl/postgresql/client/private.key' do
    content lazy { node['shared']['client_key'] }
    owner node['postgresql']['user']
    group node['postgresql']['group']
    mode '0600'
    action :create
  end

  file '/etc/ssl/postgresql/client/public.crt' do
    content lazy { node['shared']['client_crt'] }
    owner node['postgresql']['user']
    group node['postgresql']['group']
    mode '0644'
    action :create
  end

  log "SSL certificates retrieved and configured for postgresql#{node_id}.#{domain}"
end

# Configure PostgreSQL replica settings
template "#{node['postgresql']['config_dir']}/postgresql.conf" do
  source 'postgresql_replica.conf.erb'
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
    max_replication_slots: 0,
    hot_standby: 'on',
    hot_standby_feedback: 'on',
    max_standby_archive_delay: '30s',
    max_standby_streaming_delay: '30s',
    wal_receiver_status_interval: '10s',
    wal_receiver_timeout: '60s',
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
ruby_block 'add_admin_entries_to_pg_hba' do
  block do
    hba_file = node['postgresql']['hba_file']
    connection_type = configure_ssl ? 'hostssl' : 'host'
    auth_options = configure_ssl ? 'clientcert=verify-ca' : ''
    # Build replication entries using cluster data
    entries = [
      "\n# PostgreSQL cluster replication access",
      "#{connection_type} all admin 0.0.0.0/0 scram-sha-256 #{auth_options}"
    ]
    
    # Append entries to pg_hba.conf
    ::File.open(hba_file, 'a') do |file|
      entries.each { |entry| file.puts entry }
    end
    
    Chef::Log.info("Added replication entries to pg_hba.conf")
  end
  only_if { ::File.exist?(node['postgresql']['hba_file']) && node['postgresql_cluster'] }
  not_if { ::File.read(node['postgresql']['hba_file']).include?('all admin') }
end

# Wait for replica access to be granted on master node
ruby_block 'Wait for replica access on master node...' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    tries = 0
    replica_access_ready = nil
    until replica_access_ready == 'true' || tries >= 30
      search_result = query.search(:node, "roles:postgresql_cluster AND metadata_postgresql_cluster_unique_id:#{unique_id} AND metadata_postgresql_cluster_node_id:1")
      unless search_result.first.empty?
        master_node = search_result.first.first
        replica_access_ready = master_node['shared'] && master_node['shared']['replica_access']
      end
      Chef::Log.info("Waiting for replica access on master node... #{replica_access_ready}")
      sleep 10
      tries += 1
    end

    if replica_access_ready != 'true'
      raise 'Replica access on master node timed out.'
    end
    
    Chef::Log.info("Replica access granted on master node. Proceeding with base backup...")
  end
  action :run
end

node.default['postgresql_cluster']['replica_backup_ready'] = 'true'
# Create base backup from master using pg_basebackup with retry logic
bash 'create_base_backup' do
  user node['postgresql']['user']
  cwd data_directory
  environment({
    'PGPASSWORD' => replication_password,
    'PGSSLCERT' => configure_ssl ? node['postgresql']['ssl_cert_file'] : nil,
    'PGSSLKEY' => configure_ssl ? node['postgresql']['ssl_key_file'] : nil,
    'PGSSLROOTCERT' => configure_ssl ? node['postgresql']['ssl_ca_file'] : nil,
    'PGSSLMODE ' => configure_ssl ? 'verify-full' : nil
  }.compact)
  code lazy {
    master_host = node['postgresql_cluster']['master_dns']
    pg_basebackup_path = node['postgresql']['bin_dir'] + '/pg_basebackup'
    <<-EOH
    for i in {1..30}; do
      rm -rf #{data_directory}/*
      echo "Attempt $i of 30: Creating base backup from master (#{master_host})..."
      if #{pg_basebackup_path} \
        -h #{master_host} \
        -D #{data_directory} \
        -U replicator \
        -v -P -W -R; then
        echo "Base backup completed successfully on attempt $i"
        echo "Don't delete this file. Deleting of this file will cause full backup of master with pg_basebackup." > #{data_directory}/replicated_from_master
        exit 0
      else
        echo "Base backup failed on attempt $i, retrying in 10 seconds..."
        if [ $i -lt 30 ]; then
          sleep 10
        fi
      fi
    done
    echo "Base backup failed after 30 attempts"
    exit 1
    EOH
  }
  not_if { ::File.exist?("#{data_directory}/replicated_from_master") }
end

# Create primary_conninfo configuration for streaming replication
template "#{node['postgresql']['config_dir']}/postgresql.auto.conf" do
  source 'postgresql.auto.conf.erb'
  owner node['postgresql']['user']
  group node['postgresql']['group']
  mode '0600'
  variables(
    master_host: lazy { node['postgresql_cluster']['master_dns'] },
    port: node['postgresql']['port'],
    replication_user: 'replicator',
    replication_password: replication_password,
    configure_ssl: configure_ssl,
    ssl_ca_file: node['postgresql']['ssl_ca_file'],
    ssl_cert_file: node['postgresql']['ssl_client_cert_file'],
    ssl_key_file: node['postgresql']['ssl_client_key_file']
  )
  sensitive true
end

service node['postgresql']['service_name'] do
  action :restart
end

# Wait for replica to be ready and in recovery mode
ruby_block 'wait_for_replica' do
  block do
    retries = 0
    max_retries = 30
    
    until retries >= max_retries
      begin
        result = `sudo -u #{node['postgresql']['user']} psql -c "SELECT pg_is_in_recovery();" 2>&1`
        if $?.exitstatus == 0 && result.include?('t')
          Chef::Log.info("PostgreSQL replica is ready and in recovery mode")
          break
        end
      rescue => e
        Chef::Log.info("Waiting for PostgreSQL replica to be ready... (#{retries}/#{max_retries})")
      end
      
      sleep 2
      retries += 1
    end
    
    if retries >= max_retries
      raise "PostgreSQL replica failed to start after #{max_retries} retries"
    end
  end
end

# Note: User creation happens on master and replicates automatically
# Admin user with cluster_password (autogenerated) and application user with user_password (email)
# are created on master and will be available on replicas through streaming replication

log "PostgreSQL replica configured successfully on postgresql#{node_id}.#{domain}" do
  level :info
end

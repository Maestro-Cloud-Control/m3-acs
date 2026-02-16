#
# Cookbook:: postgresql_cluster
# Attributes:: default
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# PostgreSQL version
default['postgresql']['version'] = '14'
default['postgresql']['mount_data_path'] = '/mnt/postgresql'
# Platform-specific configuration
case node['platform_family']
when 'rhel', 'fedora'
  # RHEL/CentOS specific paths and settings
  default['postgresql']['dir'] = '/var/lib/pgsql/14/data'
  default['postgresql']['data_dir'] = '/var/lib/pgsql/14/data'
  default['postgresql']['service_name'] = 'postgresql-14'
  default['postgresql']['bin_dir'] = '/usr/pgsql-14/bin'
  default['postgresql']['config_dir'] = '/var/lib/pgsql/14/data'
  default['postgresql']['use_rhel_packages'] = true
  case node['platform_version'].split('.').first
  when "8"
    default['postgresql']['libicu_path'] = '/tmp/libicu-rhel8.rpm'
    default['postgresql']['libicu_url'] = 'https://rpmfind.net/linux/almalinux/8/BaseOS/x86_64/os/Packages/libicu-60.3-2.el8_1.x86_64.rpm'
  when "9"
    default['postgresql']['libicu_path'] = '/tmp/libicu-rhel9.rpm'
    default['postgresql']['libicu_url'] = 'https://rpmfind.net/linux/almalinux/9/BaseOS/x86_64/os/Packages/libicu-67.1-9.el9.x86_64.rpm'
  else
    default['postgresql']['libicu_path'] = '/tmp/libicu.rpm'
    default['postgresql']['libicu_url'] = nil
  end
else
  # Debian/Ubuntu specific paths and settings
  default['postgresql']['dir'] = '/etc/postgresql/14/main'
  default['postgresql']['data_dir'] = '/var/lib/postgresql/14/main'
  default['postgresql']['service_name'] = 'postgresql@14-main'
  default['postgresql']['bin_dir'] = '/usr/lib/postgresql/14/bin'
  default['postgresql']['config_dir'] = '/etc/postgresql/14/main'
  default['postgresql']['hba_file'] = '/etc/postgresql/14/main/pg_hba.conf'
  default['postgresql']['ident_file'] = '/etc/postgresql/14/main/pg_ident.conf'
  default['postgresql']['pid_file'] = '/var/run/postgresql/14-main.pid'
  default['postgresql']['use_rhel_packages'] = false
end

# PostgreSQL user and group
default['postgresql']['user'] = 'postgres'
default['postgresql']['group'] = 'postgres'

# PostgreSQL configuration
default['postgresql']['port'] = 5432
default['postgresql']['listen_addresses'] = '0.0.0.0'
default['postgresql']['max_connections'] = 100
default['postgresql']['shared_buffers'] = '256MB'
default['postgresql']['effective_cache_size'] = '1GB'
default['postgresql']['maintenance_work_mem'] = '64MB'
default['postgresql']['checkpoint_completion_target'] = 0.9
default['postgresql']['wal_buffers'] = '16MB'
default['postgresql']['default_statistics_target'] = 100

# SSL configuration
default['postgresql']['ssl'] = true
default['postgresql']['ssl_ca_file'] = '/etc/ssl/postgresql/CAs/public.crt'
default['postgresql']['ssl_cert_file'] = '/etc/ssl/postgresql/public.crt'
default['postgresql']['ssl_key_file'] = '/etc/ssl/postgresql/private.key'
default['postgresql']['ssl_client_cert_file'] = '/etc/ssl/postgresql/client/public.crt'
default['postgresql']['ssl_client_key_file'] = '/etc/ssl/postgresql/client/private.key'

# Replication configuration
default['postgresql']['wal_level'] = 'replica'
default['postgresql']['max_wal_senders'] = 10
default['postgresql']['max_replication_slots'] = 10
default['postgresql']['hot_standby'] = 'on'
default['postgresql']['hot_standby_feedback'] = 'on'

# Authentication
default['postgresql']['password_encryption'] = 'scram-sha-256'

# Logging
default['postgresql']['log_destination'] = 'stderr'
default['postgresql']['logging_collector'] = 'on'
default['postgresql']['log_directory'] = '/var/log/postgresql'
default['postgresql']['log_filename'] = 'postgresql-%Y-%m-%d_%H%M%S.log'
default['postgresql']['log_file_mode'] = '0600'
default['postgresql']['log_truncate_on_rotation'] = 'on'
default['postgresql']['log_rotation_age'] = '1d'
default['postgresql']['log_rotation_size'] = '30MB'
default['postgresql']['log_min_messages'] = 'warning'
default['postgresql']['log_min_duration_statement'] = 1000
default['postgresql']['log_connections'] = 'on'
default['postgresql']['log_disconnections'] = 'on'
default['postgresql']['log_duration'] = 'on'
default['postgresql']['log_hostname'] = 'on'
default['postgresql']['log_line_prefix'] = '%t [%p]: %u@%d '
default['postgresql']['log_statement'] = 'ddl'
default['postgresql']['log_timezone'] = 'Etc/UTC'

# Performance tuning
default['postgresql']['random_page_cost'] = 1.1
default['postgresql']['effective_io_concurrency'] = 200


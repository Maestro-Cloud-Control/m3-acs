#
# Cookbook:: postgresql_patroni_cluster
# Attributes:: postgresql
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Device paths
default['postgresql']['data_device'] = '/dev/nvme1n1'
default['postgresql']['wal_device'] = '/dev/nvme2n1'

# User and group
default['postgresql']['user'] = 'postgres'
default['postgresql']['group'] = 'postgres'

# Directories
default['postgresql']['wal_dir'] = '/mnt/wal'
default['postgresql']['certs_dir'] = '/etc/ssl/postgresql'

case node['platform_family']
when 'debian', 'ubuntu'
  default['postgresql']['pgsql_dir'] = '/var/lib/postgresql'
  default['postgresql']['data_dir'] = '/var/lib/postgresql/14/main'
  default['postgresql']['conf_dir'] = '/var/lib/postgresql/14/main'
  default['postgresql']['service_name'] = 'postgresql@14-main'
  default['postgresql']['bin_dir'] = '/usr/lib/postgresql/14/bin'
when 'rhel', 'fedora'
  default['postgresql']['pgsql_dir'] = '/var/lib/pgsql'
  default['postgresql']['data_dir'] = '/var/lib/pgsql/data'
  default['postgresql']['conf_dir'] = '/var/lib/pgsql/data'
  default['postgresql']['service_name'] = 'postgresql'
  default['postgresql']['bin_dir'] = '/usr/pgsql-14/bin'
  case node['platform_version'].split('.').first
  when "8"
    default['postgresql']['libicu_url'] = 'https://rpmfind.net/linux/almalinux/8/BaseOS/x86_64/os/Packages/libicu-60.3-2.el8_1.x86_64.rpm'
  when "9"
    default['postgresql']['libicu_url'] = 'https://rpmfind.net/linux/almalinux/9/BaseOS/x86_64/os/Packages/libicu-67.1-10.el9_6.x86_64.rpm'
  end
  default['postgresql']['libicu_path'] = '/tmp/libicu.rpm'
end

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

# SSL configuration (optional - controlled by metadata)
default['postgresql']['ssl'] = 'on'
default['postgresql']['ssl_ca_file'] = "#{node['postgresql']['certs_dir']}/rootCA.crt"
default['postgresql']['ssl_cert_file'] = "#{node['postgresql']['certs_dir']}/server.crt"
default['postgresql']['ssl_key_file'] = "#{node['postgresql']['certs_dir']}/server.key"

# Authentication
default['postgresql']['password_encryption'] = 'scram-sha-256'

# Replication configuration
default['postgresql']['wal_level'] = 'replica'
default['postgresql']['max_wal_senders'] = 10
default['postgresql']['max_replication_slots'] = 10
default['postgresql']['hot_standby'] = 'on'
default['postgresql']['hot_standby_feedback'] = 'on'
default['postgresql']['wal_log_hints'] = 'on'

# Logging
default['postgresql']['log_destination'] = 'stderr'
default['postgresql']['logging_collector'] = 'on'
default['postgresql']['log_directory'] = '/var/log/postgresql'
default['postgresql']['log_filename'] = 'postgresql-%Y-%m-%d_%H%M%S.log'
default['postgresql']['log_file_mode'] = '0600'
default['postgresql']['log_truncate_on_rotation'] = 'off'
default['postgresql']['log_rotation_age'] = '12h'
default['postgresql']['log_rotation_size'] = '0'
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

# # PostgreSQL configuration
# default['postgresql']['port'] = 5432
# default['postgresql']['listen_addresses'] = '0.0.0.0'
# default['postgresql']['max_connections'] = 100
# default['postgresql']['shared_buffers'] = '256MB'
# default['postgresql']['effective_cache_size'] = '1GB'
# default['postgresql']['maintenance_work_mem'] = '64MB'
# default['postgresql']['checkpoint_completion_target'] = 0.9
# default['postgresql']['wal_buffers'] = '16MB'
# default['postgresql']['default_statistics_target'] = 100

# # SSL configuration
# default['postgresql']['ssl'] = true
# default['postgresql']['ssl_ca_file'] = '/etc/ssl/postgresql/CAs/public.crt'
# default['postgresql']['ssl_cert_file'] = '/etc/ssl/postgresql/public.crt'
# default['postgresql']['ssl_key_file'] = '/etc/ssl/postgresql/private.key'
# default['postgresql']['ssl_client_cert_file'] = '/etc/ssl/postgresql/client/public.crt'
# default['postgresql']['ssl_client_key_file'] = '/etc/ssl/postgresql/client/private.key'

# # Authentication
# default['postgresql']['password_encryption'] = 'scram-sha-256'

# # Replication configuration
# default['postgresql']['wal_level'] = 'replica'
# default['postgresql']['max_wal_senders'] = 10
# default['postgresql']['max_replication_slots'] = 10
# default['postgresql']['hot_standby'] = 'on'
# default['postgresql']['hot_standby_feedback'] = 'on'

# # Logging
# default['postgresql']['log_destination'] = 'stderr'
# default['postgresql']['logging_collector'] = 'on'
# default['postgresql']['log_directory'] = '/var/log/postgresql'
# default['postgresql']['log_filename'] = 'postgresql-%Y-%m-%d_%H%M%S.log'
# default['postgresql']['log_file_mode'] = '0600'
# default['postgresql']['log_truncate_on_rotation'] = 'off'
# default['postgresql']['log_rotation_age'] = '12h'
# default['postgresql']['log_rotation_size'] = '0'
# default['postgresql']['log_min_messages'] = 'warning'
# default['postgresql']['log_min_duration_statement'] = 1000
# default['postgresql']['log_connections'] = 'on'
# default['postgresql']['log_disconnections'] = 'on'
# default['postgresql']['log_duration'] = 'on'
# default['postgresql']['log_hostname'] = 'on'
# default['postgresql']['log_line_prefix'] = '%t [%p]: %u@%d '
# default['postgresql']['log_statement'] = 'ddl'
# default['postgresql']['log_timezone'] = 'Etc/UTC'

# # Performance tuning
# default['postgresql']['random_page_cost'] = 1.1
# default['postgresql']['effective_io_concurrency'] = 200

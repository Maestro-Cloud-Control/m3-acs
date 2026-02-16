#
# Cookbook:: postgresql
# Attributes:: default
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# PostgreSQL version
default['postgresql_rhel']['version'] = '14'
default['postgresql_rhel']['gpg_key_uri'] = 'https://ftp.postgresql.org/pub/repos/yum/keys/RPM-GPG-KEY-PGDG-AARCH64-RHEL8'

# PostgreSQL directories
default['postgresql_rhel']['dir'] = '/etc/postgresql/14/main'
default['postgresql_rhel']['data_dir'] = '/var/lib/postgresql/14/main'

# PostgreSQL user and group
default['postgresql_rhel']['user'] = 'postgres'
default['postgresql_rhel']['group'] = 'postgres'

# PostgreSQL service
default['postgresql_rhel']['service_name'] = 'postgresql-14'

# PostgreSQL configuration
default['postgresql_rhel']['port'] = 5432
default['postgresql_rhel']['listen_addresses'] = '0.0.0.0'
default['postgresql_rhel']['max_connections'] = 100
default['postgresql_rhel']['shared_buffers'] = '256MB'
default['postgresql_rhel']['effective_cache_size'] = '1GB'
default['postgresql_rhel']['maintenance_work_mem'] = '64MB'
default['postgresql_rhel']['checkpoint_completion_target'] = 0.9
default['postgresql_rhel']['wal_buffers'] = '16MB'
default['postgresql_rhel']['default_statistics_target'] = 100

# SSL configuration
default['postgresql_rhel']['certs_dir'] = '/etc/ssl/postgresql'
default['postgresql_rhel']['ssl_cert_file'] = '/etc/ssl/postgresql/public.crt'
default['postgresql_rhel']['ssl_key_file'] = '/etc/ssl/postgresql/private.key'
default['postgresql_rhel']['ssl_ca_file'] = '/etc/ssl/postgresql/CAs/public.crt'

# Authentication
default['postgresql_rhel']['password_encryption'] = 'scram-sha-256'

# Logging
default['postgresql_rhel']['log_destination'] = 'stderr'
default['postgresql_rhel']['logging_collector'] = 'on'
default['postgresql_rhel']['log_directory'] = '/var/log/postgresql'
default['postgresql_rhel']['log_filename'] = 'postgresql-%Y-%m-%d_%H%M%S.log'
default['postgresql_rhel']['log_file_mode'] = '0600'
default['postgresql_rhel']['log_truncate_on_rotation'] = 'on'
default['postgresql_rhel']['log_rotation_age'] = '1d'
default['postgresql_rhel']['log_rotation_size'] = '30MB'
default['postgresql_rhel']['log_min_messages'] = 'warning'
default['postgresql_rhel']['log_min_duration_statement'] = 1000
default['postgresql_rhel']['log_connections'] = 'on'
default['postgresql_rhel']['log_disconnections'] = 'on'
default['postgresql_rhel']['log_duration'] = 'on'
default['postgresql_rhel']['log_hostname'] = 'on'
default['postgresql_rhel']['log_line_prefix'] = '%t [%p]: %u@%d '
default['postgresql_rhel']['log_statement'] = 'ddl'
default['postgresql_rhel']['log_timezone'] = 'Etc/UTC'

# Performance tuning
default['postgresql_rhel']['random_page_cost'] = 1.1
default['postgresql_rhel']['effective_io_concurrency'] = 200


# APM Server package and version
default['apm_server']['version'] = '8.19.5'
default['apm_server']['user'] = 'apm-server'
default['apm_server']['group'] = 'apm-server'

# Directory settings
default['apm_server']['config_dir'] = '/etc/apm-server'
default['apm_server']['data_dir'] = '/var/lib/apm-server'
default['apm_server']['log_dir'] = '/var/log/apm-server'
default['apm_server']['ssl_dir'] = '/etc/apm-server/ssl'

# Network settings
default['apm_server']['host'] = '0.0.0.0:8200'
default['apm_server']['port'] = '8200'

# Output settings
default['apm_server']['output_type'] = 'logstash' # or 'elasticsearch'

# Performance settings
default['apm_server']['max_connections'] = 0
default['apm_server']['max_event_size'] = 307200
default['apm_server']['idle_timeout'] = '45s'
default['apm_server']['read_timeout'] = '3600s'
default['apm_server']['shutdown_timeout'] = '30s'
default['apm_server']['write_timeout'] = '30s'

# Queue settings
default['apm_server']['queue_mem_events'] = 4096
default['apm_server']['queue_mem_flush_min_events'] = 2048
default['apm_server']['queue_mem_flush_timeout'] = '1s'

# Logging
default['apm_server']['log_level'] = 'info'

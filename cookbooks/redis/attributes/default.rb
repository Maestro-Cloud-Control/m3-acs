# Redis package and version
case node['platform_family']
when 'ubuntu', 'debian'
  default['redis']['version'] = '6:8.0.3-1rl1~jammy1'
  default['redis']['service_name'] = 'redis-server'
  default['redis']['config_dir'] = '/etc/redis'
when 'rhel', 'fedora'
  default['redis']['version'] = '6:6.2.7-1rl1~jammy1'
  default['redis']['service_name'] = 'redis'
  case node['platform_version']
  when /^8\./
    default['redis']['repourl'] = 'http://packages.redis.io/rpm/rockylinux8'
    default['redis']['config_dir'] = '/etc'
  when /^9\./
    default['redis']['repourl'] = 'http://packages.redis.io/rpm/rockylinux9'
    default['redis']['config_dir'] = '/etc/redis'
  end
end

default['redis']['data_volume_device'] = '/dev/nvme1n1'

# Network settings
default['redis']['bind'] = '0.0.0.0'

# Directory settings

default['redis']['data_dir'] = '/var/lib/redis'
default['redis']['log_dir'] = '/var/log/redis'
default['redis']['ssl_dir'] = '/etc/redis/ssl'

# Memory management
default['redis']['maxmemory'] = '' # Leave empty for no limit
default['redis']['maxmemory_policy'] = 'allkeys-lru'

# TLS/SSL settings
default['redis']['tls_protocols'] = 'TLSv1.2 TLSv1.3'
default['redis']['tls_ciphers'] = 'ECDHE+AESGCM:ECDHE+CHACHA20:DHE+AESGCM:DHE+CHACHA20:!aNULL:!MD5:!DSS'

# Performance settings
default['redis']['databases'] = 16
default['redis']['tcp_keepalive'] = 300
default['redis']['tcp_backlog'] = 511

# Persistence settings
default['redis']['save_intervals'] = [
  '900 1',   # Save if at least 1 key changed in 900 seconds
  '300 10',  # Save if at least 10 keys changed in 300 seconds  
  '60 10000' # Save if at least 10000 keys changed in 60 seconds
]

# AOF settings
default['redis']['appendonly'] = false
default['redis']['appendfsync'] = 'everysec'

# Logging
default['redis']['loglevel'] = 'notice'
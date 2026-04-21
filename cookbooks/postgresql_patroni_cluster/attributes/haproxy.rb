#
# Cookbook:: postgresql_patroni_cluster
# Attributes:: haproxy
#
# Copyright:: 2025, The Authors, All Rights Reserved.

default['haproxy']['version'] = '2.8'
default['haproxy']['user'] = 'haproxy'
default['haproxy']['group'] = 'haproxy'

# Directories
default['haproxy']['config_dir'] = '/etc/haproxy'
default['haproxy']['config_file'] = '/etc/haproxy/haproxy.cfg'
default['haproxy']['certs_dir'] = '/etc/haproxy/ssl'

# Frontend configuration
default['haproxy']['frontend']['bind_port'] = 5432
default['haproxy']['frontend']['mode'] = 'tcp'

# Backend configuration
default['haproxy']['backend']['mode'] = 'tcp'
default['haproxy']['backend']['balance'] = 'roundrobin'
default['haproxy']['backend']['check_interval'] = '3s'
default['haproxy']['backend']['check_port'] = 8008

# Stats configuration
default['haproxy']['stats']['enable'] = true
default['haproxy']['stats']['port'] = 7000
default['haproxy']['stats']['uri'] = '/stats'
default['haproxy']['stats']['refresh'] = '5s'

# Timeouts
default['haproxy']['timeout']['connect'] = '10s'
default['haproxy']['timeout']['client'] = '15m'
default['haproxy']['timeout']['server'] = '15m'

# Logging
default['haproxy']['log']['facility'] = 'local0'
default['haproxy']['log']['level'] = 'info'

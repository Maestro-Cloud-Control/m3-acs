#
# Cookbook:: openbao_cluster
# Attributes:: haproxy
#
# Copyright:: 2025, The Authors, All Rights Reserved.

default['haproxy']['user'] = 'haproxy'
default['haproxy']['group'] = 'haproxy'

# Directories
default['haproxy']['config_dir'] = '/etc/haproxy'
default['haproxy']['config_file'] = '/etc/haproxy/haproxy.cfg'

# Stats configuration
default['haproxy']['stats']['enable'] = true
default['haproxy']['stats']['port'] = 7000
default['haproxy']['stats']['uri'] = '/stats'
default['haproxy']['stats']['refresh'] = '30s'

# Timeouts
default['haproxy']['timeout']['connect'] = '10s'
default['haproxy']['timeout']['client'] = '1m'
default['haproxy']['timeout']['server'] = '1m'

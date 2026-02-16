#
# Cookbook:: postgresql_patroni_cluster
# Attributes:: patroni
#
# Copyright:: 2025, The Authors, All Rights Reserved.

default['patroni']['version'] = '4.1.0'
default['patroni']['user'] = 'postgres'
default['patroni']['group'] = 'postgres'

# Directories
default['patroni']['config_dir'] = '/etc/patroni'
default['patroni']['config_file'] = '/etc/patroni/patroni.yml'
default['patroni']['certs_dir'] = '/etc/patroni/ssl'
default['patroni']['log_dir'] = '/var/log/patroni'

# Cluster configuration
default['patroni']['scope'] = 'postgres_cluster'
default['patroni']['namespace'] = '/service/'

# etcd authentication
default['patroni']['etcd']['username'] = 'patroni'
default['patroni']['etcd']['password'] = nil  # Set from metadata

# REST API
default['patroni']['rest_api']['listen'] = '0.0.0.0:8008'
default['patroni']['rest_api']['connect_address'] = "#{node['ipaddress']}:8008"

# Bootstrap configuration
default['patroni']['bootstrap']['dcs']['ttl'] = 30
default['patroni']['bootstrap']['dcs']['loop_wait'] = 10
default['patroni']['bootstrap']['dcs']['retry_timeout'] = 10
default['patroni']['bootstrap']['dcs']['maximum_lag_on_failover'] = 1048576
default['patroni']['bootstrap']['dcs']['postgresql']['use_pg_rewind'] = true
default['patroni']['bootstrap']['dcs']['postgresql']['use_slots'] = true

# Watchdog
default['patroni']['watchdog']['mode'] = 'off'

# Tags
default['patroni']['tags']['nofailover'] = false
default['patroni']['tags']['noloadbalance'] = false
default['patroni']['tags']['clonerom'] = false
default['patroni']['tags']['nosync'] = false

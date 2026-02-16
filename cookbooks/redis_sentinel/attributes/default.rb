default['redis_sentinel']['config_dir'] = '/etc/redis'
default['redis_sentinel']['data_dir'] = '/var/lib/redis'
default['redis_sentinel']['log_dir'] = '/var/log/redis'
# default['redis_sentinel']['version'] = '6.2.7'

default['redis_sentinel']['tls_protocols'] = 'TLSv1.2 TLSv1.3'
default['redis_sentinel']['tls_ciphers'] = 'ECDHE+AESGCM:ECDHE+CHACHA20:DHE+AESGCM:DHE+CHACHA20:!aNULL:!MD5:!DSS'

default['redis']['data_volume_device'] = '/dev/nvme1n1'

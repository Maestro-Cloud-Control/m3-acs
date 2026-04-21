default['redis']['config_dir'] = '/etc/redis'
default['redis']['data_dir'] = '/var/lib/redis'
default['redis']['log_dir'] = '/var/log/redis'
# default['redis']['version'] = '6.2.7'

default['redis']['tls_protocols'] = 'TLSv1.2 TLSv1.3'
default['redis']['tls_ciphers'] = 'ECDHE+AESGCM:ECDHE+CHACHA20:DHE+AESGCM:DHE+CHACHA20:!aNULL:!MD5:!DSS'

default['redis']['data_volume_device'] = '/dev/nvme1n1'

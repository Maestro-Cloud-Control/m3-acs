default['etcd']['version'] = '3.6.6'
default['etcd']['bin_url'] = 'https://github.com/etcd-io/etcd/releases/download/v3.6.6/etcd-v3.6.6-linux-amd64.tar.gz'

default['etcd']['user'] = 'etcd'
default['etcd']['group'] = 'etcd'

default['etcd']['data_dir'] = '/var/lib/etcd'
default['etcd']['config_dir'] = '/etc/etcd'
default['etcd']['certs_dir'] = '/etc/etcd/ssl'

default['etcd']['client_port'] = 2379
default['etcd']['peer_port'] = 2380

# Authentication
default['etcd']['auth']['enable'] = true
default['etcd']['auth']['root_user'] = 'root'
default['etcd']['auth']['patroni_user'] = 'patroni'
default['etcd']['auth']['patroni_role'] = 'patroni_role'
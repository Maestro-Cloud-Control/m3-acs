default['rabbitmq_cluster']['user']                   = 'rabbitmq'
default['rabbitmq_cluster']['group']                  = 'rabbitmq'
default['rabbitmq_cluster']['home_dir']               = '/var/lib/rabbitmq'
default['rabbitmq_cluster']['config_dir']             = '/etc/rabbitmq'
default['rabbitmq_cluster']['cookie_path']            = '/var/lib/rabbitmq/.erlang.cookie'
default['rabbitmq_cluster']['certs_dir']              = '/etc/rabbitmq/certs'

default['rabbitmq_cluster']['data_dir']               = '/var/lib/rabbitmq'
default['rabbitmq_cluster']['add_data_volume_device'] = '/dev/nvme1n1'

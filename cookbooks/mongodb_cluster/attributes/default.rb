# This is a Chef Infra Client attributes file. It can be used to specify default
# and override attributes to be applied to nodes that run this cookbook.

# For further information, see the Chef Infra documentation (https://docs.chef.io/attributes/).

# MongoDB or Percona Server for MongoDB
default['mongodb']['use_percona'] = true

default['mongodb']['version'] = '8.2'
default['mongodb']['minor_version'] = '8.2.3' 

# Percona specific settings
default['mongodb']['percona']['version'] = '8.0'
default['mongodb']['percona']['minor_version'] = '8.0.26-11'

default['mongodb']['service_name'] = 'mongod'
default['mongodb']['config_dir'] = '/etc'
default['mongodb']['backup_user'] = 'backup'

case node['platform_family'] 
  when 'rhel', 'fedora'
    default['mongodb']['user'] = 'mongod'
    default['mongodb']['group'] = 'mongod'
  else
    default['mongodb']['user'] = 'mongod'
    default['mongodb']['group'] = 'mongod'
  end

# Network settings
default['mongodb']['bind'] = '0.0.0.0'
default['mongodb']['port'] = 27017
default['mongodb']['domain'] = 'service.example.com'
default['mongodb']['authorization'] = 'enabled'
default['mongodb']['data_device_name'] = '/dev/nvme1n1'
default['mongodb']['journal_device_name'] = '/dev/nvme2n1'
default['mongodb']['max_connection'] = 300
default['mongodb']['replset'] = 'replset'
default['mongodb']['monitoring_user'] = 'beats'
default['mongodb']['node_count'] = 3

default['mongodb']['audit_enabled'] = true

# Directory settings
default['mongodb']['data_dir'] = '/var/lib/mongodb'
default['mongodb']['log_dir'] = '/var/log/mongodb'
default['mongodb']['ssl_dir'] = '/etc/mongodb/ssl'
default['mongodb']['conf_dir'] = '/var/lib/mongodb'

default['mongodb']['configure_ssl'] = true
default['mongodb']['ssl_ca_file'] = lazy { "#{node['mongodb']['ssl_dir']}/CAs/public.crt"}
default['mongodb']['ssl_server_file'] = lazy { "#{node['mongodb']['ssl_dir']}/mongodb.pem"}
default['mongodb']['ssl_client_file'] = lazy { "#{node['mongodb']['ssl_dir']}/client.pem"}

default['mongodb']['key_file'] = lazy { "#{node['mongodb']['ssl_dir']}/mongo-key.pem"}

default['mongodb']['admin_username'] = 'admin'
default['mongodb']['admin_password'] = 'gnrjggqsgfdghrhhth'
default['mongodb_cluster']['mongo_uri'] = ''



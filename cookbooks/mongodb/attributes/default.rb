# MongoDB or Percona Server for MongoDB
default['mongodb']['use_percona'] = true

default['mongodb']['version'] = '8.2'
default['mongodb']['minor_version'] = '8.2.3' 
default['mongodb']['service_name'] = 'mongod'

# Percona specific settings
default['mongodb']['percona']['version'] = '8.0'
default['mongodb']['percona']['minor_version'] = '8.0.26-11'
default['mongodb']['config_dir'] = '/etc'
default['mongodb']['backup_user'] = 'backup'

case node['platform_family'] 
  when 'rhel', 'fedora'
    default['mongodb']['user'] = 'mongod'
    default['mongodb']['group'] = 'mongod'
  else
    default['mongodb']['user'] = 'mongodb'
    default['mongodb']['group'] = 'mongodb'
  end


default['mongodb']['audit_enabled'] = 'true'
# Network settings
default['mongodb']['bind'] = '0.0.0.0'
default['mongodb']['port'] = 27017
default['mongodb']['configure_ssl'] = true
default['mongodb']['domain'] = 'service.example.com'
default['mongodb']['authorization'] = 'disabled'
default['mongodb']['data_device_name'] = '/dev/nvme1n1'
default['mongodb']['journal_device_name'] = '/dev/nvme2n1'
default['mongodb']['max_connection'] = 100
default['mongodb']['monitoring_user'] = 'beats'

# Directory settings

default['mongodb']['data_dir'] = '/var/lib/mongodb'
default['mongodb']['log_dir'] = '/var/log/mongodb'
default['mongodb']['ssl_dir'] = '/etc/mongo/ssl'

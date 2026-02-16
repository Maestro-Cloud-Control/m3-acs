default['mariadb']['version'] = '10.6'

default['mariadb']['primary']['root']['password'] = 'root_password'
default['mariadb']['replicate_deny'] = {
  'binlog-ignore-db' => 'mysql,information_schema,performance_schema',
  'replicate-ignore-db' => 'mysql,information_schema,performance_schema',
}

default['mariadb']['replica']['primary_node_fqdn'] = 'example.com'
default['mariadb']['replica']['server_id'] = 2
default['mariadb']['replica']['root']['password'] = 'replicapass'
default['mariadb']['admin']['password'] = 'adminsecret'

default['mariadb']['replica']['user'] = 'rep_user'
default['mariadb']['replica']['password'] = 'rep_user_password'

default['mariadb']['galera']['cluster_name'] = 'GaleraClusterSet'
default['mariadb']['galera']['first'] = 'false'

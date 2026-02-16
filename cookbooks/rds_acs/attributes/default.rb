default['rds_acs']['installation_type'] = 'postgresql'
default['rds_acs']['root_password'] = 'ILikeRandomPasswords!'
default['rds_acs']['bind_address'] = '0.0.0.0'
default['rds_acs']['mysqld']['port'] = 3306
default['rds_acs']['default_db_name'] = 'db1'
default['rds_acs']['default_db_user'] = 'user1'
default['rds_acs']['tmp_dir'] = '/tmp'


default['rds_acs']['mariadb']['version'] = '10.6'

default['rds_acs']['postgresql']['version'] = '14'

default['rds_acs']['ssl']['certs_dir'] = '/etc/ssl/private/rds'

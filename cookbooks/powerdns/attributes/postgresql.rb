# User and group
default['postgresql']['user'] = 'postgres'
default['postgresql']['group'] = 'postgres'
default['postgresql']['bin_dir'] = '/usr/bin'

case node['platform_family']
when 'rhel', 'fedora'
  default['postgresql']['yum_repo_url'] = 'https://download.postgresql.org/pub/repos/yum/14/redhat/rhel-$releasever-$basearch'
  default['postgresql']['yum_gpgkey_url'] = 'https://download.postgresql.org/pub/repos/yum/keys/PGDG-RPM-GPG-KEY-RHEL'
  default['postgresql']['data_dir'] = '/var/lib/pgsql/14/data'
  default['postgresql']['service_name'] = 'postgresql-14'
  default['postgresql']['pgsql_dir'] = '/var/lib/pgsql'
when 'debian', 'ubuntu'
  default['postgresql']['data_dir'] = '/var/lib/postgresql/14/main'
  default['postgresql']['service_name'] = 'postgresql@14-main'
  default['postgresql']['pgsql_dir'] = '/var/lib/postgresql'
end


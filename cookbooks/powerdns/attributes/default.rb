case node['platform_family']
when 'rhel', 'fedora'
  default['powerdns']['repo_url'] = "https://repo.powerdns.com/centos/x86_64/#{node['platform_version'].split('.').first}"
  default['powerdns']['repo_gpg_key'] = 'https://repo.powerdns.com/CBC8B383-pub.asc'
  default['powerdns']['config_dir'] = '/etc/pdns'
  default['powerdns']['service_name'] = 'pdns'
when 'debian', 'ubuntu'
  default['powerdns']['repo_url'] = "http://repo.powerdns.com/ubuntu"
  default['powerdns']['repo_gpg_key'] = 'https://repo.powerdns.com/CBC8B383-pub.asc'
  default['powerdns']['config_dir'] = '/etc/powerdns'
  default['powerdns']['service_name'] = 'pdns'
end

default['powerdns']['api_key'] = 'changeme'
default['powerdns']['webserver_enabled'] = true
default['powerdns']['webserver_port'] = 8081
default['powerdns']['webserver_address'] = '0.0.0.0'
default['powerdns']['webserver_allow_from'] = '0.0.0.0/0'
default['powerdns']['launch'] = 'gpgsql'
default['powerdns']['master'] = true
default['powerdns']['slave'] = false
default['powerdns']['db_name'] = 'powerdns'
default['powerdns']['db_user'] = 'powerdns'
default['powerdns']['db_host'] = 'localhost'
default['powerdns']['db_port'] = 5432
default['powerdns']['data_volume_device'] = '/dev/nvme1n1'

# PowerDNS Recursor settings
case node['platform_family']
when 'rhel', 'fedora'
  default['powerdns']['recursor_config_dir'] = '/etc/pdns-recursor'
  default['powerdns']['recursor_service_name'] = 'pdns-recursor'
when 'debian', 'ubuntu'
  default['powerdns']['recursor_config_dir'] = '/etc/powerdns'
  default['powerdns']['recursor_service_name'] = 'pdns-recursor'
end

default['powerdns']['recursor_port'] = 53
default['powerdns']['recursor_webserver_port'] = 8082
default['powerdns']['authoritative_port'] = 5300
default['powerdns']['forward_zones_recursive'] = true
default['powerdns']['enable_recursor'] = false

case node['platform_family']
when 'rhel', 'fedora'
  default['bareos']['repo_script'] = "https://download.bareos.org/current/EL_#{node['platform_version'].split('.').first}/add_bareos_repositories.sh"
when 'debian', 'ubuntu'
  default['bareos']['repo_script'] = "https://download.bareos.org/current/xUbuntu_#{node['platform_version']}/add_bareos_repositories.sh"
end

default['bareos']['scripts_dir'] = '/usr/lib/bareos/scripts'
default['bareos']['bconsole_restapi_user'] = 'api-admin'

case node['platform_family']
when 'rhel', 'fedora'
  default['bareos']['webui_root'] = '/usr/share/bareos-webui/public'
when 'debian'
  default['bareos']['webui_root'] = '/usr/share/bareos-webui/public'
else
  default['bareos']['webui_root'] = '/usr/share/bareos-webui/public'
end

default['nginx']['server_name'] = node['metadata']['common']['fqdn'] rescue node['fqdn']
default['bareos']['certs_dir'] = '/etc/bareos/ssl'
default['bareos_server']['storage_dir'] = '/var/lib/bareos/storage'
default['bareos_server']['data_volume_device'] = '/dev/nvme1n1'
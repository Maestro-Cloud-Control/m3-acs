default['bareos']['cript_dir'] = '/usr/lib/bareos/scripts/'
default['bareos']['port'] = '8800'

case node['platform']
when 'ubuntu'
  default['bareos']['reposcript'] = "https://download.bareos.org/current/xUbuntu_#{node['platform_version']}/add_bareos_repositories.sh"
  default['bareos']['bin_path'] = "/paas-storage/bareos/ubuntu_#{node['platform_version']}/add_bareos_repositories.sh"
when 'centos', 'redhat'
  default['bareos']['reposcript'] = "https://download.bareos.org/current/EL_#{node['platform_version'].split('.').first}/add_bareos_repositories.sh"
  default['bareos']['bin_path'] = "/paas-storage/bareos/el_#{node['platform_version'].split('.').first}/add_bareos_repositories.sh"
end

default['python']['venv']['status'] = ''

default['bareos']['bconsole_restapi']['user'] = 'api_admin'


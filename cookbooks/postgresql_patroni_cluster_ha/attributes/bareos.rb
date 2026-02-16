case node['platform_family']
when 'rhel', 'fedora'
  default['bareos']['repo_script'] = "https://download.bareos.org/current/EL_#{node['platform_version'].split('.').first}/add_bareos_repositories.sh"
when 'debian', 'ubuntu'
  default['bareos']['repo_script'] = "https://download.bareos.org/current/xUbuntu_#{node['platform_version']}/add_bareos_repositories.sh"
end
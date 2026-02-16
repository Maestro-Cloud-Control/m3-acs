default['redmine']['version'] = '5.1.4'
default['redmine']['release_url'] = "https://www.redmine.org/releases/redmine-#{node['redmine']['version']}.tar.gz"
default['redmine']['bin_path'] = "/paas-storage/redmine/redmine-#{node['redmine']['version']}.tar.gz"
default['redmine']['tmp_file_path'] = "#{Chef::Config['file_cache_path']}/redmine.tar.gz"

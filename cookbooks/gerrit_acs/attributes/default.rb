release = default['gerrit']['version'] = '3.9.1'

default['gerrit']['release_package'] = "https://gerrit-releases.storage.googleapis.com/gerrit-#{release}.war"
default['gerrit']['bin_path'] = "/paas-storage/gerrit/gerrit-#{node['gerrit']['version']}.war"
default['gerrit']['tmp_file_path'] = "#{Chef::Config['file_cache_path']}/gerrit.war"
default['gerrit']['user'] = 'gerrit'
default['gerrit']['group'] = 'gerrit'
default['gerrit']['dir'] = '/opt/gerrit'
default['gerrit']['port'] = '80' # not 8080, is used for localhost
default['gerrit']['ssh_port'] = '29418'

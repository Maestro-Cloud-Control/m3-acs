default['docker']['compose']['version'] = '2.29.2'

default['docker']['registry']['base']['dir'] = '/opt/registry'
default['docker']['registry']['cache']['dir'] = '/var/chef/cache'
default['docker']['registry']['backup']['dir'] = '/opt/registry/backup'

default['docker']['registry']['download_url'] = "https://github.com/docker/compose/releases/download/v#{node['docker']['compose']['version']}/docker-compose-linux-x86_64"
default['docker']['registry']['bin_path'] = "/paas-storage/docker_registry/docker-compose-linux-x86_64"

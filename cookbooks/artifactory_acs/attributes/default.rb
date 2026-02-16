override['nginx']['repo_source'] = 'epel'
default['artifactory']['version'] = '7.77.9'
default['source_url'] = "https://releases.jfrog.io/artifactory/artifactory-debs/pool/jfrog-artifactory-oss/jfrog-artifactory-oss-#{node['artifactory']['version']}.deb"
default['bin_path'] = "paas-storage/artifactory/jfrog-artifactory-oss-#{node['artifactory']['version']}.deb"

default['artifactory']['home'] = '/opt/artifactory'
default['artifactory']['user'] = 'artifactory'
default['artifactory']['group'] = 'artifactory'

default['artifactory']['install_java'] = false
default['artifactory']['data_dir'] = '/artifactory/filestore'

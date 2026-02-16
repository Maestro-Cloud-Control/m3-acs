default['minio']['user'] = 'minio'
default['minio']['usercomm'] = 'MinIO User'
default['minio']['group'] = 'minio'
default['minio']['dir'] = '/opt/minio'
default['minio']['logdir'] = '/var/log/minio'
default['minio']['root_user'] = 'admin'
default['minio']['source'] = 'https://dl.min.io/server/minio/release/linux-amd64/archive/'

default['minio']['stored_release'] = '20250422221226.0.0'
case node['platform_family']
when 'debian'
  default['minio']['bin_path'] = "/paas-storage/minio/minio_#{node['minio']['stored_release']}_amd64.deb"
when 'rhel'
  default['minio']['bin_path'] = "/paas-storage/minio/minio-#{node['minio']['stored_release']}-1.x86_64.rpm"
end

default['minio']['certs_dir'] = '/etc/minio/certs'
default['minio']['client_url'] = 'https://dl.min.io/client/mc/release/linux-amd64/archive/mc.RELEASE.2025-05-21T01-59-54Z'
default['minio']['home'] = '/home/minio'
default['minio']['config_dir'] = '/etc/minio'
default['minio']['env_file'] = '/etc/default/minio'

# KES Integration
default['minio']['enable_kes'] = false
default['minio']['kes_endpoint'] = 'https://127.0.0.1:7373'

# Default KES configuration (can be overridden by metadata)
default['metadata']['minio']['configure_kes'] = 'false'


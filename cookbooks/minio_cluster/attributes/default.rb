default['minio_cluster']['user'] = 'minio'
default['minio_cluster']['usercomm'] = 'MinIO User'
default['minio_cluster']['group'] = 'minio'
default['minio_cluster']['dir'] = '/data/minio'
default['minio_cluster']['logdir'] = '/var/log/minio'
default['minio_cluster']['root_user'] = 'admin'
default['minio_cluster']['source'] = 'https://dl.min.io/server/minio/release/linux-amd64/archive/'
default['minio_cluster']['stored_release'] = '20250422221226.0.0'
# default['minio_cluster']['stored_release'] = '20250723155402.0.0'
default['minio_cluster']['bin_path'] = "/paas-storage/minio/minio_#{node['minio_cluster']['stored_release']}_amd64.deb"
default['minio_cluster']['certs_dir'] = '/etc/minio/certs'
default['minio_cluster']['client_url'] = 'https://dl.min.io/client/mc/release/linux-amd64/archive/mc.RELEASE.2025-05-21T01-59-54Z'
default['minio_cluster']['data_device'] = '/dev/nvme1n1'

# KES Integration
default['minio_cluster']['enable_kes'] = true
default['minio_cluster']['kes_endpoint'] = 'https://127.0.0.1:7373'

# Default KES configuration (can be overridden by metadata)
default['metadata']['minio_cluster']['configure_kes'] = 'false'


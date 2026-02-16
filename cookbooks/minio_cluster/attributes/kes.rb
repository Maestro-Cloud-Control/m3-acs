default['minio_cluster']['kes_url'] = 'https://github.com/minio/kes/releases/download/2025-03-12T09-35-18Z/kes-linux-amd64'

# KES Configuration
default['minio_cluster']['kes']['user'] = 'kes'
default['minio_cluster']['kes']['group'] = 'kes'
default['minio_cluster']['kes']['home'] = '/home/kes'
default['minio_cluster']['kes']['config_dir'] = '/etc/kes'
default['minio_cluster']['kes']['systemd_path'] = '/etc/systemd/system/kes.service'
default['minio_cluster']['kes']['tls_dir'] = '/etc/kes/tls'
default['minio_cluster']['kes']['server_config_path'] = '/etc/kes/config.yaml'
default['minio_cluster']['kes']['server_key_path'] = '/etc/kes/tls/server.key'
default['minio_cluster']['kes']['server_crt_path'] = '/etc/kes/tls/server.cert'
default['minio_cluster']['kes']['server_ip'] = '127.0.0.1'
default['minio_cluster']['kes']['server_dns'] = 'localhost'
default['minio_cluster']['kes']['port'] = '7373'

# MinIO KES Client Configuration
default['minio_cluster']['kes_client']['dir'] = '/etc/minio/kes-client'
default['minio_cluster']['kes_client']['key_path'] = '/etc/minio/kes-client/client.key'
default['minio_cluster']['kes_client']['crt_path'] = '/etc/minio/kes-client/client.cert'
default['minio_cluster']['kes_client']['server_tls_path'] = '/etc/minio/kes-client/tls/server.cert'
default['minio_cluster']['kes_client']['api_key_file_path'] = '/etc/minio/kes-client/minio.key'
default['minio_cluster']['kes_client']['name'] = 'MinIO'


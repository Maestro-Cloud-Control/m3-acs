default['minio']['kes_url'] = 'https://github.com/minio/kes/releases/download/2025-03-12T09-35-18Z/kes-linux-amd64'

# KES Configuration
default['minio']['kes']['user'] = 'kes'
default['minio']['kes']['group'] = 'kes'
default['minio']['kes']['home'] = '/home/kes'
default['minio']['kes']['config_dir'] = '/etc/kes'
default['minio']['kes']['systemd_path'] = '/etc/systemd/system/kes.service'
default['minio']['kes']['tls_dir'] = '/etc/kes/tls'
default['minio']['kes']['server_config_path'] = '/etc/kes/config.yaml'
default['minio']['kes']['server_key_path'] = '/etc/kes/tls/server.key'
default['minio']['kes']['server_crt_path'] = '/etc/kes/tls/server.cert'
default['minio']['kes']['server_ip'] = '127.0.0.1'
default['minio']['kes']['server_dns'] = 'localhost'
default['minio']['kes']['port'] = '7373'

# MinIO KES Client Configuration
default['minio']['kes_client']['dir'] = '/etc/minio/kes-client'
default['minio']['kes_client']['key_path'] = '/etc/minio/kes-client/client.key'
default['minio']['kes_client']['crt_path'] = '/etc/minio/kes-client/client.cert'
default['minio']['kes_client']['server_tls_path'] = '/etc/minio/kes-client/tls/server.cert'
default['minio']['kes_client']['api_key_file_path'] = '/etc/minio/kes-client/minio.key'
default['minio']['kes_client']['name'] = 'MinIO'

# KES Key Configuration
default['minio']['kes']['key_name_prefix'] = 'minio-'

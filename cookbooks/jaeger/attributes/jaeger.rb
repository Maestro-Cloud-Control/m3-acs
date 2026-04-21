# Jaeger service configuration
default['jaeger']['version'] = '2.10.0'
default['jaeger']['release_version'] = '1.73.0'
default['jaeger']['user'] = 'jaeger'
default['jaeger']['usercomm'] = 'Jaeger User'
default['jaeger']['group'] = 'jaeger'
default['jaeger']['install_dir'] = '/opt/jaeger'
default['jaeger']['data_dir'] = '/var/lib/jaeger'
default['jaeger']['log_dir'] = '/var/log/jaeger'
default['jaeger']['config_dir'] = '/etc/jaeger'
default['jaeger']['certs_dir'] = '/etc/jaeger/ssl'
default['jaeger']['home'] = '/home/jaeger'

# Download URLs
default['jaeger']['archive_name'] = "jaeger-#{node['jaeger']['version']}-linux-amd64.tar.gz"
default['jaeger']['source_url'] = "https://download.jaegertracing.io/v#{node['jaeger']['release_version']}/#{node['jaeger']['archive_name']}"

# Service ports
default['jaeger']['query']['port'] = 16686
default['jaeger']['collector']['grpc_port'] = 14250
default['jaeger']['collector']['http_port'] = 14268
default['jaeger']['agent']['compact_port'] = 6831

# Storage configuration
default['jaeger']['storage']['type'] = 'memory'

# SSL/TLS configuration
default['jaeger']['ssl']['cert_dir'] = '/etc/nginx/ssl'
default['jaeger']['ssl']['cert_file'] = '/etc/nginx/ssl/jaeger.crt'
default['jaeger']['ssl']['key_file'] = '/etc/nginx/ssl/jaeger.key'
default['jaeger']['ssl']['ca_file'] = '/etc/nginx/ssl/ca.crt'

default['jaeger']['username'] = 'admin'

# Default metadata configuration (can be overridden by metadata)
default['metadata']['jaeger']['configure_ssl'] = 'false'
default['metadata']['jaeger']['storage_type'] = 'memory'
default['metadata']['jaeger']['nginx_port'] = '443'
default['metadata']['jaeger']['password'] = 'admin123'

# Elasticsearch storage metadata configuration (only used if elasticsearch_url is provided)
default['metadata']['jaeger']['elasticsearch_url'] = ''

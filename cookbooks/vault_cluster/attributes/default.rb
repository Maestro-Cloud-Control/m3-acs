default['vault_cluster']['user'] = 'vault'
default['vault_cluster']['group'] = 'vault'
default['vault_cluster']['usercomm'] = 'Vault User'
default['vault_cluster']['config_dir'] = '/etc/vault'
default['vault_cluster']['certs_dir'] = '/etc/vault/certs'
default['vault_cluster']['data_dir'] = '/opt/vault/data'
default['vault_cluster']['log_dir'] = '/var/log/vault'
default['vault_pki']['token'] = ""

default['vault_cluster']['version'] = '1.20.4'
default['vault_cluster']['url'] = "https://releases.hashicorp.com/vault/#{node['vault_cluster']['version']}/vault_#{node['vault_cluster']['version']}_linux_amd64.zip"
default['vault_cluster']['mount_data_path'] = '/mnt/vault'
default['vault_cluster']['add_data_volume_device'] = '/dev/nvme1n1'

# Default metadata overrides
default['metadata']['vault_cluster']['setup_haproxy'] = 'false'

# Telemetry
default['vault_cluster']['unauthenticated_metrics_access'] = false
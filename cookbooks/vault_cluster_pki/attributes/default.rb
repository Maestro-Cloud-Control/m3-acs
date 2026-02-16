default['vault_cluster_pki']['user'] = 'vault'
default['vault_cluster_pki']['group'] = 'vault'
default['vault_cluster_pki']['usercomm'] = 'Vault User'
default['vault_cluster_pki']['config_dir'] = '/etc/vault'
default['vault_cluster_pki']['certs_dir'] = '/etc/vault/certs'
default['vault_cluster_pki']['data_dir'] = '/opt/vault/data'
default['vault_cluster_pki']['log_dir'] = '/var/log/vault'

default['vault_cluster_pki']['version'] = '1.20.4'
default['vault_cluster_pki']['url'] = "https://releases.hashicorp.com/vault/#{node['vault_cluster_pki']['version']}/vault_#{node['vault_cluster_pki']['version']}_linux_amd64.zip"
default['vault_cluster_pki']['add_data_volume_device'] = '/dev/nvme1n1'
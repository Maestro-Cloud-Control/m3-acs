default['openbao_cluster']['user'] = 'openbao'
default['openbao_cluster']['group'] = 'openbao'
default['openbao_cluster']['usercomm'] = 'openbao User'
default['openbao_cluster']['config_dir'] = '/etc/openbao'
default['openbao_cluster']['certs_dir'] = '/etc/openbao/certs'
default['openbao_cluster']['data_dir'] = '/opt/openbao/data'
default['openbao_cluster']['log_dir'] = '/var/log/openbao'
default['vault_pki']['token'] = ''


default['openbao_cluster']['version'] = '2.5.4'
default['openbao_cluster']['url'] = "https://github.com/openbao/openbao/releases/download/v#{node['openbao_cluster']['version']}/bao-hsm_#{node['openbao_cluster']['version']}_Linux_x86_64.tar.gz"
default['openbao_cluster']['add_data_volume_device'] = '/dev/nvme1n1'

# Default metadata overrides
default['metadata']['openbao_cluster']['setup_haproxy'] = 'false'

# Telemetry
default['openbao_cluster']['unauthenticated_metrics_access'] = false
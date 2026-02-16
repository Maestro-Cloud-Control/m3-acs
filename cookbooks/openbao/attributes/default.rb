#
# Cookbook:: openbao
# Attributes:: defaultcookbooks/openbao/attributes
#
# Copyright:: 2025, The Authors, All Rights Reserved.

default['openbao']['user'] = 'openbao'
default['openbao']['group'] = 'openbao'
default['openbao']['version'] = '2.4.4'
default['openbao']['certs_dir'] = '/etc/ssl/openbao'
default['openbao']['data_device_name'] = '/dev/nvme1n1'
default['openbao']['jornal_device_name'] = '/dev/nvme2n1'

case node['platform_family']
when 'debian', 'ubuntu'
  default['openbao']['data_dir'] = '/opt/openbao/data'
  default['openbao']['conf_dir'] = '/etc/'
  default['openbao']['log_file'] = '/var/log/openbao.log'
  default['openbao']['service_name'] = 'openbao'
end

# openbao configuration
default['openbao']['port'] = 8200
default['openbao']['bind'] = '0.0.0.0'

# SSL configuration
default['openbao']['ssl'] = true
default['openbao']['ssl_ca_file'] = '/etc/ssl/openbao/CAs/public.crt'
default['openbao']['ssl_cert_file'] = '/etc/ssl/openbao/public.crt'
default['openbao']['ssl_key_file'] = '/etc/ssl/openbao/private.key'
default['openbao']['ssl_client_cert_file'] = '/etc/ssl/openbao/client/public.crt'
default['openbao']['ssl_client_key_file'] = '/etc/ssl/openbao/client/private.key'
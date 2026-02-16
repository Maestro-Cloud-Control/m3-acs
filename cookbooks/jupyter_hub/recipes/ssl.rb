#
# Cookbook:: jupyter_hub
# Recipe:: ssl
#
# Copyright:: 2024, All Rights Reserved.

fqdn = node['metadata']['common']['fqdn']

node.override['ssl_certificate']['items'] = [
  {
    'name' => fqdn,
    'common_name' => fqdn,
    'source' => 'self-signed',
  },
]

node.override['nginx_proxy']['proxies'] = {
  fqdn => {
    'port' => '8000',
    'ssl_key' => fqdn,
    'cookbook' => 'proxy',
  },
}

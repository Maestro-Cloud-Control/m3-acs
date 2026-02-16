fqdn = node['metadata']['prometheus']['domain']

# Use existing SSL certificates from /etc/prometheus/ssl/
node.override['nginx_proxy']['proxies'] = {
  fqdn => {
    'port' => '9090',
    'ssl_key_path' => '/etc/prometheus/ssl/server.key',
    'ssl_certificate_path' => '/etc/prometheus/ssl/server.crt',
    'cookbook' => 'proxy',
  },
}

if node['platform_family'] == 'rhel'
  node.override['nginx_proxy']['ssl_key_dir'] = '/etc/pki/tls/private'
  node.override['nginx_proxy']['ssl_certificate_dir'] = '/etc/pki/tls/certs'

  execute 'allow nginx to connect to localhost' do
    command 'setsebool -P httpd_can_network_connect 1'
    not_if 'getsebool httpd_can_network_connect | grep "on$"'
  end
end
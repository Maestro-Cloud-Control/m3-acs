fqdn = "#{node['metadata']['elastic_stack_cluster']['hostname']}.#{node['metadata']['elastic_stack_cluster']['kibana_domain']}"

node.override['nginx_proxy']['proxies'] = {
  fqdn => {
    'port' => '5601',
    'ssl_key_path' => "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.key",
    'ssl_certificate_path' => "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.fullchain.crt",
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

  execute 'add firewall exception for port 80' do
    command 'firewall-cmd --permanent --add-port=80/tcp && firewall-cmd --reload'
    not_if 'firewall-cmd --list-ports | grep "80/tcp"'
  end

  execute 'add firewall exception for port 443' do
    command 'firewall-cmd --permanent --add-port=443/tcp && firewall-cmd --reload'
    not_if 'firewall-cmd --list-ports | grep "443/tcp"'
  end
end
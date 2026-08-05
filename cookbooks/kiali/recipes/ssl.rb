fqdn = "#{node['metadata']['kiali']['hostname']}.#{node['metadata']['kiali']['domain']}"

admin_user_name = node['kiali']['username']
admin_user_password = node['metadata']['kiali']['admin_user_password']

# Install htpasswd utility
case node['platform_family']
when 'debian'
  package 'apache2-utils' do
    action :install
  end
when 'rhel', 'amazon'
  package 'httpd-tools' do
    action :install
  end
end

# Create htpasswd file for basic authentication
execute 'create_htpasswd' do
  command "htpasswd -cb /etc/nginx/.htpasswd '#{admin_user_name}' '#{admin_user_password}'"
  creates '/etc/nginx/.htpasswd'
  action :run
  only_if { admin_user_name && admin_user_password }
end


node.override['nginx_proxy']['proxies'] = {
  fqdn => {
    'port' => "#{node['kiali']['port']}",
    'ssl_key_path' => "#{node['kiali']['certs_dir']}/private.key",
    'ssl_certificate_path' => "#{node['kiali']['certs_dir']}/public.crt",
    'location_config' => [
      '    auth_basic "Basic UI";',
      '    auth_basic_user_file /etc/nginx/.htpasswd;',
      '    # WebSocket support',
      '    proxy_set_header Upgrade $http_upgrade;',
      '    proxy_set_header Connection "upgrade";',
    ],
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
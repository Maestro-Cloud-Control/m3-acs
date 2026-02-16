#
# Cookbook:: jaeger
# Recipe:: ssl
#
# Copyright:: 2025, The Authors, All Rights Reserved.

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
execute 'create_jaeger_htpasswd' do
  command "htpasswd -cb /etc/nginx/.htpasswd_jaeger '#{node['jaeger']['username']}' '#{node['metadata']['jaeger']['password']}'"
  creates '/etc/nginx/.htpasswd_jaeger'
  action :run
  only_if { node['jaeger']['username'] && node['metadata']['jaeger']['password'] }
end

fqdn = "#{node['metadata']['jaeger']['hostname']}.#{node['metadata']['jaeger']['domain']}"
jaeger_port = node['metadata']['jaeger']['query_port']

# Configure nginx proxy with SSL and basic auth
if node['metadata']['jaeger']['configure_ssl'] == 'true'
  # Use existing SSL certificates
  node.override['nginx_proxy']['proxies'] = {
    fqdn => {
      'port' => jaeger_port.to_s,
      'ssl_key_path' => node['jaeger']['ssl']['key_file'],
      'ssl_certificate_path' => node['jaeger']['ssl']['cert_file'],
      'location_config' => [
        '    auth_basic "Jaeger UI";',
        '    auth_basic_user_file /etc/nginx/.htpasswd_jaeger;',
        '    # WebSocket support',
        '    proxy_set_header Upgrade $http_upgrade;',
        '    proxy_set_header Connection "upgrade";',
      ],
      'cookbook' => 'proxy',
    },
  }
else
  # No SSL configuration
  node.override['nginx_proxy']['proxies'] = {
    fqdn => {
      'port' => jaeger_port.to_s,
      'location_config' => [
        '    auth_basic "Jaeger UI";',
        '    auth_basic_user_file /etc/nginx/.htpasswd_jaeger;',
        '    # WebSocket support',
        '    proxy_http_version 1.1;',
        '    proxy_set_header Upgrade $http_upgrade;',
        '    proxy_set_header Connection "upgrade";',
      ],
      'cookbook' => 'proxy',
    },
  }
end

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
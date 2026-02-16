#
# Cookbook:: jaeger
# Recipe:: configure_nginx
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Platform-specific nginx configuration
case node['platform_family']
when 'rhel', 'amazon'
  # SELinux configuration for RHEL
  execute 'allow nginx to connect to localhost' do
    command 'setsebool -P httpd_can_network_connect 1'
    not_if 'getsebool httpd_can_network_connect | grep "on$"'
    only_if 'which getenforce'
  end
  
  # Firewall configuration for RHEL
  execute 'allow nginx in firewall' do
    command 'firewall-cmd --permanent --add-service=http && firewall-cmd --permanent --add-service=https && firewall-cmd --reload'
    only_if 'systemctl is-active firewalld'
    action :run
  end

  # Create sites-available and sites-enabled directories for RHEL
  %w[sites-available sites-enabled].each do |dir|
    directory "/etc/nginx/#{dir}" do
      owner 'root'
      group 'root'
      mode '0755'
      recursive true
      action :create
    end
  end

  # Replace nginx.conf with our template that includes sites-enabled
  template '/etc/nginx/nginx.conf' do
    source 'nginx.conf.erb'
    owner 'root'
    group 'root'
    mode '0644'
    notifies :reload, 'service[nginx]', :delayed
  end

  # Remove default config from conf.d
  file '/etc/nginx/conf.d/default.conf' do
    action :delete
    notifies :reload, 'service[nginx]', :delayed
  end

when 'debian'
  # Remove default site on Ubuntu/Debian
  file '/etc/nginx/sites-enabled/default' do
    action :delete
    notifies :reload, 'service[nginx]', :delayed
  end
end

# Create htpasswd file for basic authentication
execute 'create_jaeger_htpasswd' do
  command "htpasswd -cb /etc/nginx/.htpasswd_jaeger '#{node['jaeger']['username']}' '#{node['metadata']['jaeger']['password']}'"
  creates '/etc/nginx/.htpasswd_jaeger'
  action :run
  only_if { node['jaeger']['username'] && node['metadata']['jaeger']['password'] }
end

server_name = node['metadata']['jaeger']['domain'].to_s.empty? ? node['metadata']['common']['fqdn'] : node['metadata']['jaeger']['domain']

# Create nginx site configuration for Jaeger
template '/etc/nginx/sites-available/jaeger' do
  source 'nginx_jaeger.conf.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    server_name: server_name,
    ssl_enabled: node['metadata']['jaeger']['configure_ssl'] == 'true',
    ssl_cert_path: node['jaeger']['ssl']['cert_file'],
    ssl_key_path: node['jaeger']['ssl']['key_file'],
    jaeger_port: node['metadata']['jaeger']['query_port'] || node['jaeger']['query']['port']
  )
  notifies :reload, 'service[nginx]', :delayed
end

# Enable the site
link '/etc/nginx/sites-enabled/jaeger' do
  to '/etc/nginx/sites-available/jaeger'
  action :create
  notifies :reload, 'service[nginx]', :delayed
end

# Create SSL directory and certificate if SSL is enabled
if node['metadata']['jaeger']['configure_ssl'] == 'true'
  directory '/etc/nginx/ssl' do
    owner 'root'
    group 'root'
    mode '0755'
    action :create
  end

  execute 'generate_nginx_ssl_cert' do
    command <<-EOH
      openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
      -keyout #{node['jaeger']['ssl']['key_file']} \
      -out #{node['jaeger']['ssl']['cert_file']} \
      -subj "/C=US/ST=State/L=City/O=Organization/OU=OrgUnit/CN=#{server_name}"
    EOH
    creates node['jaeger']['ssl']['cert_file']
    notifies :reload, 'service[nginx]', :delayed
  end
end

# Start and enable nginx service
service 'nginx' do
  action [:enable, :start]
  supports [:start, :stop, :restart, :reload, :status]
end

#
# Cookbook:: jaeger
# Recipe:: configure_jaeger
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Create jaeger configuration file
template "#{node['jaeger']['config_dir']}/jaeger.yaml" do
  source 'jaeger.yaml.erb'
  owner node['jaeger']['user']
  group node['jaeger']['group']
  mode '0644'
  variables(
    query_port: node['metadata']['jaeger']['query_port'] || node['jaeger']['query']['port'],
    elasticsearch_url: node['metadata']['jaeger']['elasticsearch_url'] == "-" ? nil : node['metadata']['jaeger']['elasticsearch_url'],
    ssl_enabled: node['metadata']['jaeger']['configure_ssl'] == 'true',
    tls_cert_file: "#{node['jaeger']['certs_dir']}/jaeger.crt",
    tls_key_file: "#{node['jaeger']['certs_dir']}/jaeger.key",
  )
  action :create
  notifies :restart, 'service[jaeger]', :delayed
end

# Create UI configuration file
template "#{node['jaeger']['config_dir']}/ui.json" do
  source 'ui.json.erb'
  owner node['jaeger']['user']
  group node['jaeger']['group']
  mode '0644'
  action :create
  notifies :restart, 'service[jaeger]', :delayed
end

# Create systemd service file for Jaeger All-in-One
template '/etc/systemd/system/jaeger.service' do
  source 'jaeger.service.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    user: node['jaeger']['user'],
    group: node['jaeger']['group'],
    install_dir: node['jaeger']['install_dir'],
    data_dir: node['jaeger']['data_dir'],
    log_dir: node['jaeger']['log_dir'],
  )
  notifies :run, 'execute[systemctl-daemon-reload]', :immediately
  notifies :restart, 'service[jaeger]', :delayed
end

# SSL certificates are managed by nginx recipe
# Jaeger service will use the same certificates as nginx when SSL is enabled

# Reload systemd daemon
execute 'systemctl-daemon-reload' do
  command 'systemctl daemon-reload'
  action :nothing
end

if node['platform_family'] == 'rhel'
  execute 'Open ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=16686/tcp
    firewall-cmd --permanent --add-port=4317/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end

  execute 'Add SELinux port exceptions for Kafka' do
    command <<-EOF
    semanage port -a -t http_port_t -p tcp 16686 || semanage port -m -t http_port_t -p tcp 16686
    semanage port -a -t http_port_t -p tcp 4317 || semanage port -m -t http_port_t -p tcp 4317
    EOF
    action :run
    only_if { `getenforce`.chomp != 'Disabled' }
  end
end

# Enable and start Jaeger service
service 'jaeger' do
  action [:enable, :start]
end

# Create log rotation for Jaeger logs
template '/etc/logrotate.d/jaeger' do
  source 'jaeger.logrotate.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    log_dir: node['jaeger']['log_dir'],
    user: node['jaeger']['user'],
    group: node['jaeger']['group']
  )
  action :create
end

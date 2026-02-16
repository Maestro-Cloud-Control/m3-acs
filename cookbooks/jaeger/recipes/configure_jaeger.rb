#
# Cookbook:: jaeger
# Recipe:: configure_jaeger
#
# Copyright:: 2025, The Authors, All Rights Reserved.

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
    config_dir: node['jaeger']['config_dir'],
    data_dir: node['jaeger']['data_dir'],
    log_dir: node['jaeger']['log_dir'],
    storage_type: node['metadata']['jaeger']['storage_type'] || node['jaeger']['storage']['type'],
    query_port: node['metadata']['jaeger']['query_port'] || node['jaeger']['query']['port'],
    collector_grpc_port: node['metadata']['jaeger']['collector_grpc_port'] || node['jaeger']['collector']['grpc_port'],
    collector_http_port: node['metadata']['jaeger']['collector_http_port'] || node['jaeger']['collector']['http_port'],
    agent_compact_port: node['metadata']['jaeger']['agent_compact_port'] || node['jaeger']['agent']['compact_port'],
    ssl_enabled: node['metadata']['jaeger']['configure_ssl'] == 'true'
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

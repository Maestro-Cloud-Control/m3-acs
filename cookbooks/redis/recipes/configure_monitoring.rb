# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['redis']['monitoring_server']
node.force_override['monitoring']['service_agent_name'] = "redis"
node.normal['monitoring']['hostname'] = node['metadata']['redis']['hostname']
node.normal['monitoring']['ssl_enabled'] = true
node.save

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'
include_recipe 'elastic_stack_cluster::install_heartbeat'

configure_ssl = node['metadata']['redis']['configure_ssl'] == 'true'
hostname = node['metadata']['redis']['hostname']
domain = node['metadata']['redis']['domain']
service_port = configure_ssl ? "#{node['metadata']['redis']['port'].to_i + 1}" : node['metadata']['redis']['port']

# Add hostname to /etc/hosts for local monitoring
execute 'add redis hostname to /etc/hosts' do
  command "echo '127.0.0.1 #{hostname}.#{domain}' >> /etc/hosts"
  not_if "grep '#{hostname}.#{domain}' /etc/hosts"
end

log "Redis monitoring SSL configuration: configure_ssl=#{configure_ssl}, port=#{service_port}" do
  level :info
end

# Configure Heartbeat monitor for Redis
template '/etc/heartbeat/monitors.d/redis-tcp.yml' do
  source 'monitors/heartbeat/tcp.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: 'redis-tcp',
    monitor_name: 'Redis Check',
    schedule: '@every 30s',
    hosts: ["#{hostname}.#{domain}:#{service_port}"],
    check_send: nil,
    check_receive: nil,
    ssl_enabled: configure_ssl,
    ssl_ca: configure_ssl ? '/etc/redis/ssl/ca.crt' : nil,
    # ssl_certificate: configure_ssl ? '/etc/redis/ssl/server.crt' : nil,
    # ssl_key: configure_ssl ? '/etc/redis/ssl/server.key' : nil,
    ssl_verification_mode: 'certificate',
    timeout: '5s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end

# Enable Redis module for Filebeat
execute 'enable filebeat redis module' do
  command 'filebeat modules enable redis'
  not_if "filebeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w redis"
end

# Configure Filebeat Redis module
template '/etc/filebeat/modules.d/redis.yml' do
  source 'modules/filebeat/redis.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  force_unlink true
  variables(
    log_paths: ["/var/log/redis/redis-*.log"],
    port: service_port,
    password: node['metadata']['redis']['admin_password'],
    ssl_enabled: configure_ssl,
    ssl_ca: configure_ssl ? "/etc/redis/ssl/ca.crt" : nil,
    ssl_certificate: configure_ssl ? "/etc/redis/ssl/server.crt" : nil,
    ssl_key: configure_ssl ? "/etc/redis/ssl/server.key" : nil
  )
  notifies :restart, 'service[filebeat]', :delayed
end

# Enable Redis module for Metricbeat
execute 'enable metricbeat redis module' do
  command 'metricbeat modules enable redis'
  not_if "metricbeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w redis"
end

# Configure Metricbeat Redis module
template '/etc/metricbeat/modules.d/redis.yml' do
  source 'modules/metricbeat/redis.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  force_unlink true
  variables(
    port: service_port,
    host: "#{hostname}.#{domain}",
    password: node['metadata']['redis']['admin_password'],
    ssl_enabled: configure_ssl,
    ssl_ca: configure_ssl ? "/etc/redis/ssl/ca.crt" : nil,
    # ssl_certificate: configure_ssl ? "/etc/redis/ssl/server.crt" : nil,
    # ssl_key: configure_ssl ? "/etc/redis/ssl/server.key" : nil
  )
  notifies :restart, 'service[metricbeat]', :delayed
end
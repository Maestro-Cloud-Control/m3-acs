# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['redis_sentinel']['monitoring_server']
node.force_override['monitoring']['service_agent_name'] = "redis"
node.normal['monitoring']['hostname'] = node['metadata']['redis_sentinel']['hostname']
node.normal['monitoring']['ssl_enabled'] = true
node.save

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'
include_recipe 'elastic_stack_cluster::install_heartbeat'

hostname = node['metadata']['redis_sentinel']['hostname']
domain = node['metadata']['redis_sentinel']['domain']
fqdn = "#{hostname}.#{domain}"
node_id = node['metadata']['redis_sentinel']['node_id']
configure_ssl = node['metadata']['redis_sentinel']['configure_ssl'] == 'true'
service_port = configure_ssl ? "#{node['metadata']['redis_sentinel']['port'].to_i + 1}" : node['metadata']['redis_sentinel']['port']
sentinel_port = "2#{service_port.to_i}"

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
    schedule: '@every 10s',
    hosts: ["#{fqdn}:#{service_port}"],
    ssl_enabled: configure_ssl,
    ssl_ca: configure_ssl ? '/etc/redis/ssl/ca.crt' : nil,
    ssl_certificate: configure_ssl ? '/etc/redis/ssl/server.crt' : nil,
    ssl_key: configure_ssl ? '/etc/redis/ssl/server.key' : nil,
    ssl_verification_mode: 'certificate',
    timeout: '5s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end

# Configure Heartbeat monitor for Sentinel
template '/etc/heartbeat/monitors.d/sentinel-tcp.yml' do
  source 'monitors/heartbeat/tcp.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: 'redis-sentinel-tcp',
    monitor_name: 'Redis Sentinel Check',
    schedule: '@every 10s',
    hosts: ["#{fqdn}:#{sentinel_port}"],
    ssl_enabled: configure_ssl,
    ssl_ca: configure_ssl ? '/etc/redis/ssl/ca.crt' : nil,
    ssl_certificate: configure_ssl ? '/etc/redis/ssl/server.crt' : nil,
    ssl_key: configure_ssl ? '/etc/redis/ssl/server.key' : nil,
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
    password: node['metadata']['redis_sentinel']['auth_password'],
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
    host: fqdn,
    port: service_port,
    password: node['metadata']['redis_sentinel']['auth_password'],
    ssl_enabled: configure_ssl,
    ssl_ca: configure_ssl ? "/etc/redis/ssl/ca.crt" : nil,
    ssl_certificate: configure_ssl ? "/etc/redis/ssl/server.crt" : nil,
    ssl_key: configure_ssl ? "/etc/redis/ssl/server.key" : nil
  )
  notifies :restart, 'service[metricbeat]', :delayed
end
# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['redis']['monitoring_server']
node.force_override['monitoring']['service_agent_name'] = "redis"
node.normal['monitoring']['ssl_enabled'] = true
node.save

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'

service_port = node['metadata']['redis']['port']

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
  variables(
    log_paths: ["/var/log/redis/redis-*.log"],
    port: service_port,
    password: node['metadata']['redis']['admin_password']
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
  variables(
    port: service_port,
    password: node['metadata']['redis']['admin_password']
  )
  notifies :restart, 'service[metricbeat]', :delayed
end
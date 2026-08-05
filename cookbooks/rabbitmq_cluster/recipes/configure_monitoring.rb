node_id = node['metadata']['rabbitmq_cluster']['node_id']
port = node['metadata']['rabbitmq_cluster']['configure_ssl'] == 'true' ? 5671 : 5672
hostname = node['metadata']['rabbitmq_cluster']['hostname']
domain = node['metadata']['rabbitmq_cluster']['domain']
admin_username = node['metadata']['rabbitmq_cluster']['admin_name']
admin_password = node['metadata']['rabbitmq_cluster']['admin_password']
configure_ssl = node['metadata']['rabbitmq_cluster']['configure_ssl'] == 'true'

# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['rabbitmq_cluster']['monitoring_server']
node.normal['monitoring']['service_agent_name'] = "rabbitmq"
node.normal['monitoring']['hostname'] = node['metadata']['rabbitmq_cluster']['hostname']
node.normal['monitoring']['ssl_enabled'] = true

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'
include_recipe 'elastic_stack_cluster::install_heartbeat'

# Enable MongoDB module for Filebeat
execute 'enable filebeat rabbitmq module' do
  command 'filebeat modules enable rabbitmq'
  not_if "filebeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w rabbitmq"
end
 
# Configure Filebeat for mongodb logs
template '/etc/filebeat/modules.d/rabbitmq.yml' do
  source 'modules/filebeat/rabbitmq.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0600'
  sensitive true
  variables(
    log_enabled: true,
    log_paths: [
      '/var/log/rabbitmq/*'
    ]
  )
  notifies :restart, 'service[filebeat]', :delayed
end

# Enable MongoDB module for Metricbeat
execute 'enable metricbeat rabbitmq module' do
  command 'metricbeat modules enable rabbitmq'
  not_if "metricbeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w rabbitmq"
end

# template '/etc/metricbeat/modules.d/rabbitmq.yml' do
#   source 'modules/metricbeat/rabbitmq.yml.erb'
#   cookbook 'elastic_stack_cluster'
#   owner 'root'
#   group 'root'
#   mode '0644'
#   variables lazy {
#     {
#       metricsets: ['dbstats', 'status', 'collstats', 'metrics', 'replstatus'],
#       period: '60s',
#       mongodb_hosts: [
#         "mongodb://#{node['mongodb']['monitoring_user']}:#{node['monitoring']['metricbeat_db_password']}@#{node['mongodb_cluster']['hosts']}/?replicaSet=#{node['mongodb']['replset']}" 
#       ],
#       ssl_enabled: configure_ssl,
#       ssl_verification_mode: 'full',
#       ssl_ca: "#{node['mongodb']['ssl_dir']}/CAs/public.crt",
#       ssl_certificate: "#{node['mongodb']['ssl_dir']}/client/client.crt",
#       ssl_key: "#{node['mongodb']['ssl_dir']}/client/client.key"
#     }
#   }
#   notifies :restart, 'service[metricbeat]', :delayed
# end

template '/etc/heartbeat/monitors.d/rabbitmq-tcp.yml' do
  source 'monitors/heartbeat/tcp.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables lazy {
    {
      monitor_id: "rabbitmq-tcp",
      monitor_name: "RabbitMQ Check",
      schedule: '@every 30s',
      hosts: ["#{hostname}.#{domain}:#{port}"],
      ssl_enabled: configure_ssl,
      ssl_ca: configure_ssl ? "#{node['rabbitmq_cluster']['certs_dir']}/ca.crt" : nil,
      timeout: '5s'
    }
  }
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end
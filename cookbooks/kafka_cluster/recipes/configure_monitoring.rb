# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['kafka_node']['monitoring_server']
node.force_override['monitoring']['service_agent_name'] = "kafka"
node.normal['monitoring']['ssl_enabled'] = true

node_id = node['metadata']['kafka_node']['node_id']
hostname = node['metadata']['kafka_node']['hostname']
domain = node['metadata']['kafka_node']['domain']
configure_schema_registry = node['metadata']['kafka_node']['configure_schema_registry']
node.save

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'
include_recipe 'elastic_stack_cluster::install_heartbeat'

# Configure Heartbeat monitor for Kafka (local node only)
template '/etc/heartbeat/monitors.d/kafka-tcp.yml' do
  source 'monitors/heartbeat/tcp.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: "kafka-tcp-port-node-#{node_id}",
    monitor_name: "Kafka Port Check #{node_id}",
    schedule: '@every 10s',
    hosts: ["#{hostname}.#{domain}:9092"],
    timeout: '5s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end

# Configure Heartbeat monitor for Kafka Connect
template '/etc/heartbeat/monitors.d/kafka-connect-tcp.yml' do
  source 'monitors/heartbeat/tcp.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: "kafka-connect-node-#{node_id}",
    monitor_name: "Kafka Connect Port Check #{node_id}",
    schedule: '@every 10s',
    hosts: ["#{hostname}.#{domain}:8083"],
    timeout: '5s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end

# Configure Heartbeat monitor for Schema Registry (conditional)
if configure_schema_registry == 'true'
  template '/etc/heartbeat/monitors.d/schema-registry-tcp.yml' do
    source 'monitors/heartbeat/tcp.yml.erb'
    cookbook 'elastic_stack_cluster'
    owner 'root'
    group 'root'
    mode '0644'
    variables(
      monitor_id: "kafka-schema-registry-node-#{node_id}",
      monitor_name: "Kafka Schema Registry Port Check #{node_id}",
      schedule: '@every 10s',
      hosts: ["#{hostname}.#{domain}:8082"],
      timeout: '5s'
    )
    notifies :restart, 'service[heartbeat-elastic]', :delayed
  end
end

# Enable Kafka module for Filebeat
execute 'enable filebeat kafka module' do
  command 'filebeat modules enable kafka'
  not_if "filebeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w kafka"
end

# Configure Filebeat Kafka module
template '/etc/filebeat/modules.d/kafka.yml' do
  source 'modules/filebeat/kafka.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    log_paths: [
      "#{node['kafka']['dir']}/logs/controller.log*",
      "#{node['kafka']['dir']}/logs/server.log*",
      "#{node['kafka']['dir']}/logs/state-change.log*",
      "#{node['kafka']['dir']}/logs/log-cleaner.log*",
      "#{node['kafka']['dir']}/logs/kafka-authorizer.log*",
      "#{node['kafka']['dir']}/logs/kafka-request.log*",
      "#{node['kafka']['dir']}/logs/kafka-*.log*"
    ],
    kafka_home: node['kafka']['dir']
  )
  notifies :restart, 'service[filebeat]', :delayed
end

# Enable Kafka module for Metricbeat
execute 'enable metricbeat kafka module' do
  command 'metricbeat modules enable kafka'
  not_if "metricbeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w kafka"
end

# Configure Metricbeat Kafka module
template '/etc/metricbeat/modules.d/kafka.yml' do
  source 'modules/metricbeat/kafka.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    protocol_metricsets: ['partition', 'consumergroup'],
    jolokia_metricsets: ['broker'],
    period: '10s',
    protocol_hosts: ["#{hostname}.#{domain}:9092"],
    jolokia_hosts: ['localhost:8778'],
    topics: [],
    ssl_enabled: true,
    ssl_certificate_authorities: ["#{node['kafka']['dir']}/ssl/kafka-ca.crt"],
    ssl_certificate: "#{node['kafka']['dir']}/ssl/kafka.fullchain.crt",
    ssl_key: "#{node['kafka']['dir']}/ssl/kafka.key",
    jolokia_ssl_certificate_authorities: nil,
    jolokia_ssl_certificate: nil,
    jolokia_ssl_key: nil
  )
  notifies :restart, 'service[metricbeat]', :delayed
end


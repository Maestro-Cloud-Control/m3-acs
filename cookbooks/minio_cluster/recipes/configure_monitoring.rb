# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['minio_cluster']['monitoring_server']
node.force_override['monitoring']['service_agent_name'] = "minio"
node.normal['monitoring']['hostname'] = node['metadata']['minio_cluster']['hostname']
node.normal['monitoring']['ssl_enabled'] = true
node.save

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'
include_recipe 'elastic_stack_cluster::install_heartbeat'

# Get MinIO port from metadata (default 9000)
minio_port = node['metadata']['minio_cluster']['port'] || '9000'
minio_ssl = node['metadata']['minio_cluster']['configure_ssl'] == 'true'
hostname = node['metadata']['minio_cluster']['hostname']
domain = node['metadata']['minio_cluster']['domain']
minio_protocol = minio_ssl ? 'https' : 'http'
node_id = node['metadata']['minio_cluster']['node_id']

# Configure Heartbeat monitor for MinIO health
template '/etc/heartbeat/monitors.d/minio-health.yml' do
  source 'monitors/heartbeat/http.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: "minio-health-http",
    monitor_name: "MinIO Liveness Check Node",
    schedule: '@every 30s',
    urls: ["#{minio_protocol}://#{hostname}.#{domain}:#{minio_port}/minio/health/live"],
    expected_status: [200],
    ssl_enabled: minio_ssl,
    ssl_verification_mode: 'none',
    timeout: '10s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end

# Configure Heartbeat monitor for MinIO readiness
template '/etc/heartbeat/monitors.d/minio-ready.yml' do
  source 'monitors/heartbeat/http.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: "minio-health-ready",
    monitor_name: "MinIO Readiness Check",
    schedule: '@every 30s',
    urls: ["#{minio_protocol}://#{hostname}.#{domain}:#{minio_port}/minio/health/ready"],
    expected_status: [200],
    ssl_enabled: minio_ssl,
    ssl_verification_mode: 'none',
    timeout: '10s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end

directory '/etc/filebeat/inputs.d' do
  owner 'root'
  group 'root'
  mode '0755'
  action :create
end

# Configure Filebeat for PostgreSQL logs
template '/etc/filebeat/inputs.d/minio.yml' do
  source 'inputs/filebeat/log.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0600'
  variables(
    log_paths: ['/var/log/minio/minio.log'],
    event_dataset: 'minio.log'
    #service_name: 'minio',
    # additional_fields: { 'env' => 'production' }
  )
  notifies :restart, 'service[filebeat]', :delayed
end

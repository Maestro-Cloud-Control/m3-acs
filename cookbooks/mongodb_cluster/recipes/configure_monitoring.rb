node_id = node['metadata']['mongodb_cluster']['node_id']
port = node['metadata']['mongodb_cluster']['port']
admin_username = node['metadata']['mongodb_cluster']['admin_name']
admin_password = node['metadata']['mongodb_cluster']['admin_password']
configure_ssl = node['metadata']['mongodb_cluster']['configure_ssl'] == 'true'
mongosh_ssl_options = configure_ssl ? "--tls --tlsCertificateKeyFile #{node['mongodb']['ssl_client_file']} --tlsCAFile #{node['mongodb']['ssl_ca_file']}" : ""

# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['mongodb_cluster']['monitoring_server']
node.normal['monitoring']['service_agent_name'] = "mongodb"
node.normal['monitoring']['hostname'] = node['metadata']['mongodb_cluster']['hostname']
node.normal['monitoring']['ssl_enabled'] = true

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_heartbeat'

# Enable MongoDB module for Filebeat
execute 'enable filebeat mongodb module' do
  command 'filebeat modules enable mongodb'
  not_if "filebeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w mongodb"
end
 
if node['mongodb']['audit_enabled']
  template '/etc/filebeat/inputs.d/mongodb-audit.yml' do
    source 'inputs/filebeat/log.yml.erb'
    cookbook 'elastic_stack_cluster'
    owner 'root'
    group 'root'
    mode '0600'
    sensitive true
    variables(
      log_paths: ['/var/log/mongodb/mongod-audit.log'],
      json_keys_under_root: true,
      service_name:         nil,
      additional_fields:    nil,
      event_dataset:        'mongodb.audit',
      rename_fields: [
        { 'from' => 'timestamp', 'to' => 'mongod.log.log_timestamp' }
        # { 'from' => 'log.source', 'to' => 'mongod.log.log_source' },
        # { 'from' => 'user', 'to' => 'mongod.log.user' }
      ]
    )
    notifies :restart, 'service[filebeat]', :delayed
  end
end

# Configure Filebeat for mongodb logs
template '/etc/filebeat/modules.d/mongodb.yml' do
  source 'modules/filebeat/mongodb.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0600'
  sensitive true
  variables(
    log_enabled: true,
    log_paths: [
      '/var/log/mongodb/mongod.log',
      '/var/log/mongodb/mongod.log.*'
    ]
  )
  notifies :restart, 'service[filebeat]', :delayed
end

# Generate secure password for metricbeat mongodb user if not already set
unless node['monitoring']['metricbeat_db_password']
  metricbeat_password = SecureRandom.alphanumeric(12)
  node.normal['monitoring']['metricbeat_db_password'] = metricbeat_password
end

execute 'create_monitoring_user' do
  command lazy {
    <<-COMMAND
      mongosh #{node['mongodb_cluster']['mongo_uri']} \
        #{mongosh_ssl_options} \
        --username '#{admin_username}' \
        --password '#{admin_password}' \
        --authenticationDatabase admin \
        --eval "db.getSiblingDB('admin').createUser({
          user: '#{node['mongodb']['monitoring_user']}',
          pwd: '#{node['monitoring']['metricbeat_db_password']}',
          roles: [ { role: 'clusterMonitor', db: 'admin' } ]
        })"
    COMMAND
  }
  retries 30
  retry_delay 10
  action :run
  live_stream true
  only_if {node_id.to_i == 1 && ::File.exist?('/etc/cinc/.mongodb_initialized')}
  not_if { ::File.exist?('/etc/cinc/.mongodb_monitoring_user_created') }
end

# Enable MongoDB module for Metricbeat
execute 'enable metricbeat mongodb module' do
  command 'metricbeat modules enable mongodb'
  not_if "metricbeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w mongodb"
end

template '/etc/metricbeat/modules.d/mongodb.yml' do
  source 'modules/metricbeat/mongodb.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables lazy {
    {
      metricsets: ['dbstats', 'status', 'collstats', 'metrics', 'replstatus'],
      period: '60s',
      mongodb_hosts: [
        "mongodb://#{node['mongodb']['monitoring_user']}:#{node['monitoring']['metricbeat_db_password']}@#{node['mongodb_cluster']['hosts']}/?replicaSet=#{node['mongodb']['replset']}" 
      ],
      ssl_enabled: configure_ssl,
      ssl_verification_mode: 'full',
      ssl_ca: "#{node['mongodb']['ssl_dir']}/CAs/public.crt",
      ssl_certificate: "#{node['mongodb']['ssl_dir']}/client/client.crt",
      ssl_key: "#{node['mongodb']['ssl_dir']}/client/client.key"
    }
  }
  notifies :restart, 'service[metricbeat]', :delayed
end

file '/etc/cinc/.mongodb_monitoring_user_created' do
  content "MongoDB backup user created at #{Time.now}\n"
  owner 'root'
  group 'root'
  mode '0644'
  action :create_if_missing
end

template '/etc/heartbeat/monitors.d/mongodb-tcp.yml' do
  source 'monitors/heartbeat/tcp.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables lazy {
    {
      monitor_id: "mongodb-tcp",
      monitor_name: "MongoDB Check",
      schedule: '@every 30s',
      hosts: ["#{node['mongodb_cluster']['nodes']["#{node_id}"]['dns']}:#{port}"],
      ssl_enabled: configure_ssl,
      ssl_ca: configure_ssl ? node['mongodb']['ssl_ca_file'] : nil,
      timeout: '5s'
    }
  }
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end
#
# Cookbook:: kafka_cluster
# Copyright:: 2024, The Authors, All Rights Reserved.
#
# Configures Kafka Connect in distributed mode

uid = node['metadata']['kafka_node']['unique_id']
node_id = node['metadata']['kafka_node']['node_id']
hostname = node['metadata']['kafka_node']['hostname']
domain = node['metadata']['kafka_node']['domain']
keystore_password = node['metadata']['kafka_node']['keystore_password']

# Ensure the config directory exists for Kafka Connect
directory "#{node['kafka']['dir']}/config/connect" do
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0755'
  action :create
end

# Create Kafka Connect distributed configuration

if node['platform_family'] == 'rhel'
  execute 'Open ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=8083/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end

  execute 'Add SELinux port exception for Kafka Connect' do
    command 'semanage port -a -t http_port_t -p tcp 8083 || semanage port -m -t http_port_t -p tcp 8083'
    action :run
    only_if { `getenforce`.chomp != 'Disabled' }
  end

  execute 'Add run exception for Kafka Connect' do
    command 'restorecon -v /opt/kafka/bin/connect-distributed.sh'
    action :run
    only_if { `getenforce`.chomp != 'Disabled' }
  end
end



template "#{node['kafka']['dir']}/config/connect/connect-distributed.properties" do
  source 'connect-distributed.properties.erb'
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0600'
  sensitive true
  action :create
  variables(
    bootstrap_servers: lazy { node.run_state['bootstrap_servers'] },
    group_id: "connect-cluster-#{uid}",
    ssl_truststore_location: "#{node['kafka']['dir']}/ssl/kafka.truststore.jks",
    ssl_truststore_password: keystore_password,
    ssl_keystore_location: "#{node['kafka']['dir']}/ssl/kafka.keystore.jks",
    ssl_keystore_password: keystore_password,
    config_storage_topic: "connect-cluster-configs",
    offset_storage_topic: "connect-cluster-offsets",
    status_storage_topic: "connect-cluster-status",
    config_storage_replication_factor: lazy { [node.run_state['kafka_cluster_nodes'].size, 3].min },
    offset_storage_replication_factor: lazy { [node.run_state['kafka_cluster_nodes'].size, 3].min },
    status_storage_replication_factor: lazy { [node.run_state['kafka_cluster_nodes'].size, 3].min },
    rest_host_name: "#{hostname}.#{domain}",
    rest_port: 8083,
    kafka_dir: node['kafka']['dir'],
    jdbc_connector_filename: node['kafka']['connect']['jdbc_connector']['filename'],
    plugin_paths: [
      "#{node['kafka']['dir']}/plugins"
    ]
  )
  notifies :restart, 'systemd_unit[kafka-connect.service]', :delayed
end

# Create log4j configuration for Kafka Connect
template "#{node['kafka']['dir']}/config/connect/connect-log4j.properties" do
  source 'connect-log4j.properties.erb'
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0644'
  action :create
  variables(
    log_dir: "#{node['kafka']['dir']}/logs"
  )
  notifies :restart, 'systemd_unit[kafka-connect.service]', :delayed
end

# Ensure logs directory exists
directory "#{node['kafka']['dir']}/logs" do
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0755'
  action :create
end

# Ensure plugins directory exists for Kafka Connect connectors
directory "#{node['kafka']['dir']}/plugins" do
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0755'
  action :create
end

# Copy plugins.zip from cookbook files to target machine
cookbook_file "#{node['kafka']['dir']}/plugins/plugins.zip" do
  source 'plugins.zip'
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0644'
  action :create
end

# Extract plugins.zip file
execute 'Extract Kafka Connect Plugins' do
  command "cd #{node['kafka']['dir']}/plugins && unzip -o plugins.zip"
  user node['kafka']['user']
  group node['kafka']['group']
  only_if { ::File.exist?("#{node['kafka']['dir']}/plugins/plugins.zip") }
end

# Create systemd service for Kafka Connect
systemd_unit 'kafka-connect.service' do
  content({
    Unit: {
      Description: 'Kafka Connect (Distributed)'
      # After: 'kafka.service',
      # Requires: 'kafka.service'
    },
    Service: {
      Type: 'simple',
      User: node['kafka']['user'],
      Group: node['kafka']['group'],
      Environment: [
        "KAFKA_LOG4J_OPTS=-Dlog4j.configuration=file:#{node['kafka']['dir']}/config/connect/connect-log4j.properties"
        # "KAFKA_HEAP_OPTS=-Xmx600M -Xms600M",
        # "KAFKA_JVM_PERFORMANCE_OPTS=-Xmx600M -Xms600M"
      ],
      ExecStart: "#{node['kafka']['dir']}/bin/connect-distributed.sh #{node['kafka']['dir']}/config/connect/connect-distributed.properties > /var/log/kafka-connect.log",
      ExecStop: '/bin/kill -TERM $MAINPID',
      Restart: 'always',
      RestartSec: '10'
    },
    Install: {
      WantedBy: 'multi-user.target'
    }
  })
  action [:create, :enable]
end

service 'kafka-connect' do
  action :start
end

log "Kafka Connect distributed mode configured for node #{node_id}"

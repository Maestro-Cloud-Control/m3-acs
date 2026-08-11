# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['postgresql_patroni_cluster']['monitoring_server']
node.force_override['monitoring']['service_agent_name'] = "haproxy"
node.normal['monitoring']['hostname'] = node['metadata']['postgresql_patroni_cluster']['hostname']
node.normal['monitoring']['ssl_enabled'] = true

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_heartbeat'


hostname = node['metadata']['postgresql_patroni_cluster']['hostname']
domain = node['metadata']['postgresql_patroni_cluster']['domain']
fqdn = "#{hostname}.#{domain}"
node_id = node['metadata']['postgresql_patroni_cluster']['node_id']
configure_ssl = node['metadata']['postgresql_patroni_cluster']['configure_ssl'] == 'true'
protocol = configure_ssl ? 'https' : 'http'
port = node['etcd']['client_port']
primary_port = node['haproxy']['frontend']['bind_port']
replica_port  = primary_port.to_i + 1



# Configure Heartbeat TCP monitor for HAProxy primary frontend
template '/etc/heartbeat/monitors.d/haproxy-5432.yml' do
  source 'monitors/heartbeat/tcp.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: "haproxy-api-in-#{primary_port}",
    monitor_name: "HAProxy TCP API (#{primary_port})",
    schedule: '@every 10s',
    hosts: ["#{fqdn}:#{primary_port}"],
    timeout: '10s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end

# Configure Heartbeat TCP monitor for HAProxy replica frontend
template '/etc/heartbeat/monitors.d/haproxy-5433.yml' do
  source 'monitors/heartbeat/tcp.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: "haproxy-api-in-#{replica_port}",
    monitor_name: "HAProxy TCP API (#{replica_port})",
    schedule: '@every 10s',
    hosts: ["#{fqdn}:#{replica_port}"],
    timeout: '10s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end
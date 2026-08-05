# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['postgresql_patroni_cluster']['monitoring_server']
node.force_override['monitoring']['service_agent_name'] = "etcd"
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

# Configure Heartbeat monitor for ETCD health
template '/etc/heartbeat/monitors.d/etcd-health.yml' do
  source 'monitors/heartbeat/http.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: "etcd-liveness-tcp",
    monitor_name: "ETCD Liveness Check",
    schedule: '@every 10s',
    urls: ["#{protocol}://#{fqdn}:#{port}/livez"],
    expected_status: [200],
    check_response_body: ['ok'],
    ssl_enabled: configure_ssl,
    ssl_ca: "/etc/etcd/ssl/ca.crt",
    ssl_verification_mode: 'certificate',
    ssl_certificate: "/etc/etcd/ssl/server.crt",
    ssl_key: "/etc/etcd/ssl/server.key",
    timeout: '10s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end
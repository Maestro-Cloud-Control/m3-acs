node.normal['monitoring']['enable_kibana_module'] = true
node.normal['monitoring']['server_name'] = node['metadata']['elastic_stack_cluster']['monitoring_server_name']
node.normal['monitoring']['service_agent_name'] = "kibana"
node.normal['monitoring']['ssl_enabled'] = true

node_id = node['metadata']['elastic_stack_cluster']['node_id']
hostname = node['metadata']['elastic_stack_cluster']['hostname']
domain = node['metadata']['elastic_stack_cluster']['domain']
kibana_domain = node['metadata']['elastic_stack_cluster']['kibana_domain']
configure_ssl = node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true'
node.save

include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'
include_recipe 'elastic_stack_cluster::install_heartbeat'

# Configure Heartbeat monitor for Kibana HTTPS (local node only)
template '/etc/heartbeat/monitors.d/kibana-http.yml' do
  source 'monitors/heartbeat/http.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: 'kibana-http',
    monitor_name: 'Kibana Check',
    schedule: '@every 10s',
    urls: ["https://#{hostname}.#{kibana_domain}"],
    ssl_enabled: true,
    expected_status: [200, 302],
    ssl_ca: configure_ssl ? "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack-ca.crt" : nil,
    ssl_certificate: configure_ssl ? "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.fullchain.crt" : nil,
    ssl_key: configure_ssl ? "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.key" : nil
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end


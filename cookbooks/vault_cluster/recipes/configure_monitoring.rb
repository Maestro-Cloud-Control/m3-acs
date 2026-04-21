# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['vault_cluster']['monitoring_server']
node.force_override['monitoring']['service_agent_name'] = "vault"
node.normal['monitoring']['ssl_enabled'] = true
node.save

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'
include_recipe 'elastic_stack_cluster::install_heartbeat'

# Configure Heartbeat monitor for Vault health
domain = node['metadata']['vault_cluster']['domain']
node_id = node['metadata']['vault_cluster']['node_id']
vault_dns = "vault#{node_id}.#{domain}"
vault_port = node['metadata']['vault_cluster']['api_port'] || '8200'
vault_ssl = node['metadata']['vault_cluster']['configure_ssl'] == 'true'
vault_protocol = vault_ssl ? 'https' : 'http'

template '/etc/heartbeat/monitors.d/vault-health.yml' do
  source 'monitors/heartbeat/http.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: "vault-health-sys-node-#{node_id}",
    monitor_name: "Vault Health Check Node #{node_id}",
    schedule: '@every 30s',
    urls: ["#{vault_protocol}://#{vault_dns}:#{vault_port}/v1/sys/health"],
    # 200=active, 429=standby, 472=dr-secondary, 473=perf-standby
    expected_status: [200, 429, 472, 473],
    ssl_enabled: vault_ssl,
    ssl_verification_mode: 'none',
    timeout: '10s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end
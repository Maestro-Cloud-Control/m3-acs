# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['vault_cluster']['monitoring_server']
node.force_override['monitoring']['service_agent_name'] = "vault"
node.normal['monitoring']['hostname'] = node['metadata']['vault_cluster']['hostname']
node.normal['monitoring']['ssl_enabled'] = true
node.save

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'
include_recipe 'elastic_stack_cluster::install_heartbeat'

# Configure Heartbeat monitor for Vault health
hostname = node['metadata']['vault_cluster']['hostname']
domain = node['metadata']['vault_cluster']['domain']
vault_dns = "#{hostname}.#{domain}"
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
    monitor_id: "vault-health-http",
    monitor_name: "Vault Health Check",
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

tokens_dir = node['vault_cluster']['config_dir'] + '/tokens'
tls_option  = vault_ssl ? '--tls-skip-verify' : ''

# Create metrics-read policy and token on this node (runs once per node, guarded by sentinel file)
bash 'Configure Vault metrics token' do
  code <<-EOH
    export VAULT_ADDR=#{vault_ssl ? "https://127.0.0.1:#{vault_port}" : "http://127.0.0.1:#{vault_port}"}
    export VAULT_TOKEN="$(cat #{tokens_dir}/keys | grep Root | awk -F : {'print $2'} | cut -c2-)"
    echo "$VAULT_TOKEN" | vault login #{tls_option} -

    cat > /tmp/metrics-read-policy.hcl << 'EOF'
path "sys/metrics" {
  capabilities = ["read"]
}
EOF
    vault policy write #{tls_option} metrics-read-policy /tmp/metrics-read-policy.hcl
    rm /tmp/metrics-read-policy.hcl
    vault token create #{tls_option} -policy="metrics-read-policy" -orphan -no-default-policy \
      -display-name="metrics-read" --format=json | grep 'client_token' | awk -F '"' '{print $4}' > #{tokens_dir}/metrics_token
    chmod 0640 #{tokens_dir}/metrics_token
  EOH
  not_if { ::File.exist?("#{tokens_dir}/metrics_token") }
  sensitive false
  live_stream true
end

# Enable Vault file audit device (|| true — idempotent, no error if already enabled cluster-wide)
bash 'Enable Vault audit log' do
  code <<-EOH
    export VAULT_ADDR=#{vault_ssl ? "https://127.0.0.1:#{vault_port}" : "http://127.0.0.1:#{vault_port}"}
    export VAULT_TOKEN="$(cat #{tokens_dir}/keys | grep Root | awk -F : {'print $2'} | cut -c2-)"
    echo "$VAULT_TOKEN" | vault login #{tls_option} -
    vault audit enable #{tls_option} file file_path=#{node['vault_cluster']['log_dir']}/audit.log || true
    touch #{tokens_dir}/.audit_enabled
  EOH
  not_if { ::File.exist?("#{tokens_dir}/.audit_enabled") }
  sensitive false
  live_stream true
end

# Configure Metricbeat Prometheus module to scrape Vault telemetry metrics
template '/etc/metricbeat/modules.d/vault-prometheus.yml' do
  source 'modules/metricbeat/vault.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    host: vault_dns,
    port: vault_port,
    ssl_enabled: vault_ssl,
    ca_cert_path: vault_ssl ? "#{node['vault_cluster']['certs_dir']}/CAs/public.crt" : nil,
    bearer_token_file: "#{node['vault_cluster']['config_dir']}/tokens/metrics_token"
  )
  notifies :restart, 'service[metricbeat]', :delayed
end

# Rotate Vault audit log daily, keep 30 days
# copytruncate is required: Vault holds the file descriptor open and cannot reopen on signal
logrotate_unit 'vault-audit' do
  log_paths  ["#{node['vault_cluster']['log_dir']}/audit.log"]
  frequency  'daily'
  rotate     30
  compress   true
  delaycompress true
  missingok  true
  notifempty true
  create     false
  copytruncate true
  dateext    true
  dateformat '-%Y%m%d'
  su_user    node['vault_cluster']['user']
  su_group   node['vault_cluster']['group']
  action :create
end

# Filebeat input — ship Vault audit log as raw lines to Elasticsearch
template '/etc/filebeat/inputs.d/vault-audit.yml' do
  source 'inputs/filebeat/log.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode  '0644'
  variables(
    log_paths:            ["#{node['vault_cluster']['log_dir']}/audit.log"],
    json_keys_under_root: false,
    service_name:         nil,
    additional_fields:    nil,
    event_dataset:        'vault.audit'
  )
  notifies :restart, 'service[filebeat]', :delayed
end
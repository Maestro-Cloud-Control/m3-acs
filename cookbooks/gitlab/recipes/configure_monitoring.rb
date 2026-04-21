# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['gitlab']['monitoring_server']
node.force_override['monitoring']['service_agent_name'] = "gitlab"
node.normal['monitoring']['ssl_enabled'] = true
node.save

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'
include_recipe 'elastic_stack_cluster::install_heartbeat'

hostname = node['metadata']['gitlab']['hostname']
domain = node['metadata']['gitlab']['domain']
configure_ssl = node['metadata']['gitlab']['configure_ssl'] == 'true'
protocol = configure_ssl ? 'https' : 'http'
fqdn = "#{hostname}.#{domain}"
directory '/etc/filebeat/inputs.d' do
  owner 'root'
  group 'root'
  mode '0755'
  action :create
end

# Configure Filebeat for GitLab production JSON logs
template '/etc/filebeat/inputs.d/gitlab-production-json.yml' do
  source 'inputs/filebeat/log.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0600'
  variables(
    log_paths: ['/var/log/gitlab/gitlab-rails/production_json.log'],
    event_dataset: 'gitlab.production_json',
    json_keys_under_root: true
  )
  notifies :restart, 'service[filebeat]', :delayed
end

# Configure Filebeat for GitLab production logs
template '/etc/filebeat/inputs.d/gitlab-production.yml' do
  source 'inputs/filebeat/log.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0600'
  variables(
    log_paths: ['/var/log/gitlab/gitlab-rails/production.log'],
    event_dataset: 'gitlab.production'
  )
  notifies :restart, 'service[filebeat]', :delayed
end

# Configure Filebeat for GitLab API JSON logs
template '/etc/filebeat/inputs.d/gitlab-api-json.yml' do
  source 'inputs/filebeat/log.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0600'
  variables(
    log_paths: ['/var/log/gitlab/gitlab-rails/api_json.log'],
    event_dataset: 'gitlab.api_json',
    json_keys_under_root: true
  )
  notifies :restart, 'service[filebeat]', :delayed
end

# Configure Filebeat for GitLab application logs
template '/etc/filebeat/inputs.d/gitlab-application.yml' do
  source 'inputs/filebeat/log.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0600'
  variables(
    log_paths: ['/var/log/gitlab/gitlab-rails/application.log'],
    event_dataset: 'gitlab.application'
  )
  notifies :restart, 'service[filebeat]', :delayed
end

# Configure Health Check monitor for GitLab web service
template '/etc/heartbeat/monitors.d/gitlab-health.yml' do
  source 'monitors/heartbeat/http.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: 'gitlab-health',
    monitor_name: 'GitLab UI Health Check',
    schedule: '@every 30s',
    urls: ["http://localhost/-/health"],
    expected_status: [200],
    check_response_body: ['GitLab OK'],
    ssl_enabled: configure_ssl,
    ssl_verification_mode: 'none',
    timeout: '10s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end

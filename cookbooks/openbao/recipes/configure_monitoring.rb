# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['openbao']['monitoring_server'] 
node.normal['monitoring']['service_agent_name'] = "openbao"
node.normal['monitoring']['ssl_enabled'] = true
node.save

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'

# Enable openbao module for Filebeat
# execute 'enable filebeat openbao module' do
#   command 'filebeat modules enable openbao'
#   not_if "filebeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w openbao"
# end
 
# Configure Filebeat for openbao logs
template '/etc/filebeat/inputs.d/openbao.yml' do
  source 'inputs/filebeat/log.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0600'
  sensitive true
  variables(
    log_paths: [
      '/var/log/openbao.log',
    ],
    service_name: "openbao"
  )
  notifies :restart, 'service[filebeat]', :delayed
end

# Generate secure password for metricbeat openbao user if not already set
unless node['monitoring']['metricbeat_db_password']
  metricbeat_password = SecureRandom.alphanumeric(12)
  node.normal['monitoring']['metricbeat_db_password'] = metricbeat_password
end


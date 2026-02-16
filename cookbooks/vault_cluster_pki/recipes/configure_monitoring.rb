# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['vault_cluster_pki']['monitoring_server']
node.force_override['monitoring']['service_agent_name'] = "vault"
node.normal['monitoring']['ssl_enabled'] = true
node.save

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'
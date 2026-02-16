default['elastic_stack_cluster']['user'] = "elasticsearch"
default['elastic_stack_cluster']['group'] = "elasticsearch"
default['elastic_stack_cluster']['components_version'] = "8.19.5"

default['elastic_stack_cluster']['cluster_name'] = 'elastic-cluster'
default['elastic_stack_cluster']['port'] = '9200'

default['elastic_stack_cluster']['add_data_volume_device'] = '/dev/nvme1n1'
default['elastic_stack_cluster']['data_dir'] = '/var/lib/elasticsearch'
default['elastic_stack_cluster']['snapshots_repo_dir'] = '/var/lib/elasticsearch/snapshots'
default['elastic_stack_cluster']['certs_dir'] = '/etc/elasticsearch/certs'
default['elastic_stack_cluster']['conf_dir'] = '/etc/elasticsearch'
default['elastic_stack_cluster']['bin_dir'] = case node['platform']
when 'ubuntu'
  '/usr/share/elasticsearch/bin'
when 'redhat', 'centos', 'rhel', 'amazon'
  '/usr/share/elasticsearch/bin'
else
  '/usr/share/elasticsearch/bin'
end

# Kibana settings
default['elastic_stack_cluster']['kibana_port'] = '80'
default['elastic_stack_cluster']['kibana_certs_dir'] = '/etc/kibana/certs'

# Logstash settings
default['elastic_stack_cluster']['logstash_port'] = '5044'
default['elastic_stack_cluster']['logstash_http_port'] = '8080'
default['elastic_stack_cluster']['logstash_heap_size'] = '1g'

# Monitoring settings
# configure_as_monitoring_service: Creates beats_writer user, loads dashboards
# enable_self_monitoring: Installs Metricbeat on ES+Logstash and Kibana nodes (requires configure_as_monitoring_service=true)
default['elastic_stack_cluster']['configure_as_monitoring_service'] = false
default['elastic_stack_cluster']['enable_self_monitoring'] = false

default['elastic_stack_monitoring']['user'] = "elasticsearch"
default['elastic_stack_monitoring']['group'] = "elasticsearch"
default['elastic_stack_monitoring']['components_version'] = "7.17.29"

default['elastic_stack_monitoring']['cluster_name'] = 'elastic-cluster'
default['elastic_stack_monitoring']['port'] = '9200'

default['elastic_stack_monitoring']['add_data_volume_device'] = '/dev/nvme1n1'
default['elastic_stack_monitoring']['data_dir'] = '/var/lib/elasticsearch'
default['elastic_stack_monitoring']['snapshots_repo_dir'] = '/var/lib/elasticsearch/snapshots'
default['elastic_stack_monitoring']['certs_dir'] = '/etc/elasticsearch/certs'
default['elastic_stack_monitoring']['conf_dir'] = '/etc/elasticsearch'
default['elastic_stack_monitoring']['bin_dir'] = case node['platform']
when 'ubuntu'
  '/usr/share/elasticsearch/bin'
when 'redhat', 'centos', 'rhel', 'amazon'
  '/usr/share/elasticsearch/bin'
else
  '/usr/share/elasticsearch/bin'
end

# Kibana settings
default['elastic_stack_monitoring']['kibana_port'] = '80'
default['elastic_stack_monitoring']['kibana_certs_dir'] = '/etc/kibana/certs'

# Logstash settings
default['elastic_stack_monitoring']['logstash_port'] = '5044'
default['elastic_stack_monitoring']['logstash_http_port'] = '8080'
default['elastic_stack_monitoring']['logstash_heap_size'] = '1g'

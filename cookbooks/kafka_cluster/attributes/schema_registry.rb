# Schema Registry version and download settings
default['schema_registry']['version'] = '7.8.0'
default['schema_registry']['scala_version'] = '2.13'
default['schema_registry']['package_name'] = "confluent-community-#{default['schema_registry']['version']}"
default['schema_registry']['download_url'] = "https://packages.confluent.io/archive/7.8/confluent-community-#{default['schema_registry']['version']}.tar.gz"

# Schema Registry service settings
default['schema_registry']['user'] = node['kafka']['user']
default['schema_registry']['group'] = node['kafka']['group']
default['schema_registry']['port'] = 8081
default['schema_registry']['install_dir'] = '/opt/schema-registry'
default['schema_registry']['config_dir'] = '/opt/schema-registry/config'
default['schema_registry']['log_dir'] = "/opt/schema-registry/logs/"

# Kafka connection settings
default['schema_registry']['kafka_store_topic'] = '_schemas'
default['schema_registry']['kafka_store_replication_factor'] = 3

# Schema Registry cluster settings
default['schema_registry']['schema_compatibility_level'] = 'backward'
default['schema_registry']['leader_eligibility'] = true

# JVM settings
default['schema_registry']['heap_opts'] = '-Xms512M -Xmx512M'
default['schema_registry']['jmx_port'] = 9997
default['schema_registry']['enable_jmx'] = true

# SSL/TLS settings
default['schema_registry']['ssl_keystore_location'] = "#{node['kafka']['dir']}/ssl/kafka.keystore.jks"
default['schema_registry']['ssl_keystore_password'] = 'changeit'
default['schema_registry']['ssl_key_password'] = 'changeit'
default['schema_registry']['ssl_truststore_location'] = "#{node['kafka']['dir']}/ssl/kafka.truststore.jks"
default['schema_registry']['ssl_truststore_password'] = 'changeit'

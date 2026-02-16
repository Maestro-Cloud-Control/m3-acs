release = default['kafka']['release'] = '3.9.0'
default['kafka']['user'] = 'kafka'
default['kafka']['group'] = 'kafka'
default['kafka']['dir'] = '/opt/kafka'
force_override['kafka']['logdir'] = '/opt/kafka/kafka-logs'
default['kafka']['data_device'] = '/dev/nvme1n1'
default['kafka']['source'] = "https://archive.apache.org/dist/kafka/#{release}/kafka_2.13-#{release}.tgz"
default['kafka']['bin_path'] = "/paas-storage/kafka/kafka_2.13-#{release}.tgz"

# Kafka Connect JDBC Connector settings
default['kafka']['connect']['jdbc_connector']['version'] = '10.7.6'
default['kafka']['connect']['jdbc_connector']['url'] = "https://hub-downloads.confluent.io/api/plugins/confluentinc/kafka-connect-jdbc/versions/#{default['kafka']['connect']['jdbc_connector']['version']}/confluentinc-kafka-connect-jdbc-#{default['kafka']['connect']['jdbc_connector']['version']}.zip"
default['kafka']['connect']['jdbc_connector']['filename'] = "confluentinc-kafka-connect-jdbc-#{default['kafka']['connect']['jdbc_connector']['version']}"

# PostgreSQL JDBC Driver settings
default['kafka']['connect']['postgresql_driver']['version'] = '42.7.3'
default['kafka']['connect']['postgresql_driver']['url'] = "https://jdbc.postgresql.org/download/postgresql-#{default['kafka']['connect']['postgresql_driver']['version']}.jar"

# Confluent Avro Converter settings (Confluent Hub approach)
default['kafka']['connect']['avro_converter']['version'] = '8.0.0'
default['kafka']['connect']['avro_converter']['hub_url'] = "https://hub-downloads.confluent.io/api/plugins/confluentinc/kafka-connect-avro-converter/versions/#{default['kafka']['connect']['avro_converter']['version']}/confluentinc-kafka-connect-avro-converter-#{default['kafka']['connect']['avro_converter']['version']}.zip"
default['kafka']['connect']['avro_converter']['filename'] = "confluentinc-kafka-connect-avro-converter-#{default['kafka']['connect']['avro_converter']['version']}"

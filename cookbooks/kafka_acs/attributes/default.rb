release = default['kafka']['release'] = '3.9.0'
default['kafka']['user'] = 'kafka'
default['kafka']['usercomm'] = 'German-speaking Bohemian novelist'
default['kafka']['group'] = 'kafka'
default['kafka']['dir'] = '/opt/kafka'
default['kafka']['logdir'] = '/opt/kafka/kafka-logs'
default['kafka']['data_device_path'] = '/dev/nvme1n1'
default['kafka']['certs_dir'] = '/opt/kafka/ssl'
default['kafka']['source'] = "https://archive.apache.org/dist/kafka/#{release}/kafka_2.13-#{release}.tgz"
default['kafka']['bin_path'] = "/paas-storage/kafka/kafka_2.13-#{release}.tgz"

# KRaft mode settings
default['kafka']['node_id'] = '1'

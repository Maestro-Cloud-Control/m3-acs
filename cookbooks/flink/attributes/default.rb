default['flink']['version'] = '1.17.2'
default['flink']['source'] = "https://dlcdn.apache.org/flink/flink-#{node['flink']['version']}/flink-#{node['flink']['version']}-bin-scala_2.12.tgz"
default['bin_path'] = "/paas-storage/flink/flink-#{node['flink']['version']}-bin-scala_2.12.tgz"

#
# Cookbook:: kafka-cluster
# Recipe:: default
#
# Copyright:: 2024, The Authors, All Rights Reserved.

eporch2_meta_data 'kafka' do
  name 'kafka_node'
  action :nothing
end.run_action(:update)

unique_id = node['metadata']['kafka_node']['unique_id']
role_name = 'kafka_node'
cluster_size = node['metadata']['kafka_node']['cluster_size'].to_i

cluster_data 'wait_for_kafka_nodes' do
  query "roles:#{role_name} AND metadata_kafka_node_unique_id:#{unique_id}"
  chef_role role_name
  minimum_nodes cluster_size
  wait_for_nodes true
  action :wait
end

cluster_data 'discover_kafka_nodes' do
  query "roles:#{role_name} AND metadata_kafka_node_unique_id:#{unique_id}"
  chef_role role_name
  output_attribute 'kafka_cluster_nodes'
  update_hosts true
  action :update
end

node.save
case node['platform_family']
when 'rhel', 'fedora', 'amazon'
  execute 'yum_update' do
    command 'yum -y update'
    action :run
  end
  packages = %w(
    java-11-openjdk
    unzip
    curl
  )
  package packages do
    action :install
  end
when 'debian'
  apt_update 'update' do
    action :update
  end
  packages = %w(
    openjdk-11-jdk
    unzip
    curl
  )
  package packages do
    action :install
  end
end

remote_file '/usr/share/java/jolokia-agent.jar' do
  source 'https://repo1.maven.org/maven2/org/jolokia/jolokia-agent-jvm/2.3.0/jolokia-agent-jvm-2.3.0-javaagent.jar'
  mode '0644'
  action :create
  only_if { node['metadata']['kafka_node']['enable_monitoring'] == 'true' }
end

include_recipe 'kafka_cluster::install_kafka'
include_recipe 'kafka_cluster::configure_kafka'
include_recipe 'kafka_cluster::configure_connect'

if node['metadata']['kafka_node']['configure_schema_registry'] == 'true'
  include_recipe 'kafka_cluster::configure_schema_registry'
end

if node['metadata']['kafka_node']['enable_monitoring'] == 'true'
  include_recipe 'kafka_cluster::configure_monitoring'
end

if node['metadata']['kafka_node']['enable_backup'] == 'true'
  node.normal['backup']['server_name'] = node['metadata']['kafka_node']['backup_server']
  node.normal['backup']['role'] = 'kafka'
  if node['metadata']['kafka_node']['hostname'] && node['metadata']['kafka_node']['domain']
    node.normal['backup']['fqdn'] = "#{node['metadata']['kafka_node']['hostname']}.#{node['metadata']['kafka_node']['domain']}"
  else
    node.normal['backup']['fqdn'] = node['ipaddress']
  end
  include_recipe 'bareos_server::install_client'
end
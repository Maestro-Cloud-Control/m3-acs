#
# Cookbook:: kafka-cluster
# Recipe:: default
#
# Copyright:: 2024, The Authors, All Rights Reserved.

eporch2_meta_data 'kafka' do
  name 'kafka_node'
  action :nothing
end.run_action(:update)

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
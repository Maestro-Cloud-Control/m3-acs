#
# Cookbook:: kafka-install
# Recipe:: default
#
# Copyright:: 2024, The Authors, All Rights Reserved.

eporch2_meta_data 'kafka' do
  action :nothing
end.run_action(:update)

apt_update 'update' do
    action :update
end

# package 'git'
# package 'tree'
# package 'curl'
package 'default-jre'
package 'zookeeperd'

packages = %w(
  default-jre
  zookeeperd
)

remote_file '/usr/share/java/jolokia-agent.jar' do
  source 'https://repo1.maven.org/maven2/org/jolokia/jolokia-agent-jvm/2.3.0/jolokia-agent-jvm-2.3.0-javaagent.jar'
  mode '0644'
  action :create
  only_if { node['metadata']['kafka']['enable_monitoring'] == 'true' }
end

package packages do
  action :install
end

include_recipe 'kafka_acs::kafka'

if node['metadata']['kafka']['enable_monitoring'] == 'true'
  include_recipe 'kafka_acs::configure_monitoring'
end

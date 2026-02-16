#
# Cookbook:: gerrit_acs
# Recipe:: default
#
# Copyright:: 2023, , All Rights Reserved.

include_recipe 'gerrit_acs::ssl'

apt_update 'update_all' do
  ignore_failure true
  action :update
end

package 'openjdk-17-jdk' do
  action :install
end

user node['gerrit']['user'] do
  action :create
end

group node['gerrit']['user'] do
  members node['gerrit']['user']
  action  :create
end

directory node['gerrit']['dir'] do
  owner     node['gerrit']['user']
  group     node['gerrit']['group']
  mode      '0755'
  action    :create
  recursive true
end

packet_link = node['gerrit']['release_package']
http_code = `curl -s -o /dev/null -w "%{http_code}" #{packet_link}`
node.default['http_code'] = http_code

log "Source URL returned code: #{http_code}" do
  level :info
end

log 'Standard installation...' do
  level :info
  only_if { http_code.include?('200') }
end

remote_file node['gerrit']['tmp_file_path'] do
  source node['gerrit']['release_package']
  owner node['gerrit']['user']
  group node['gerrit']['group']
  mode '0755'
  action :create
  only_if { http_code.include?('200') }
end

log 'Storage installation...' do
  level :info
  not_if { http_code.include?('200') }
end

remote_file node['gerrit']['tmp_file_path'] do
  source node['metadata']['common']['storage_url'] + node['gerrit']['bin_path']
  owner node['gerrit']['user']
  group node['gerrit']['group']
  mode '0755'
  action :create
  not_if { http_code.include?('200') }
end

execute 'Install/Initialize Gerrit' do
  command "java -jar #{node['gerrit']['tmp_file_path']} init --batch -d #{node['gerrit']['dir']}"
  user    node['gerrit']['user']
  action  :run
  not_if  { ::File.exist?("#{node['gerrit']['dir']}/bin/gerrit.sh") }
end

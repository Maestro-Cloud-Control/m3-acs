#
# Cookbook:: airbyte
# Recipe:: default
#
# Copyright:: 2024, The Authors, All Rights Reserved.

eporch2_meta_data 'airbyte' do
  action :nothing
end.run_action(:update)

apt_update 'update' do
  action :update
end

package 'ca-certificates' do
  action :upgrade
end

include_recipe 'docker_acs::install_docker'

user node['airbyte']['user'] do
  shell '/bin/false'
  home '/home/airbyte'
  manage_home true
end

group 'docker' do
  members node['airbyte']['user']
  append true
  action :modify
end

directory node['airbyte']['dir'] do
  owner'root'
  group 'docker'
  mode '0775'
  action :create
  recursive true
end

repo_link = node['airbyte']['git_source'].gsub(/\.git\z/, '')

http_code = `curl -s -o /dev/null -w "%{http_code}" #{repo_link}`
node.default['http_code'] = http_code

log "Source URL returned code: #{http_code}" do
  level :info
end

log 'Standard installation...' do
  level :info
  only_if { http_code.include? '200' }
end

git node['airbyte']['dir'] do
  repository node['airbyte']['git_source']
  depth 1
  action :sync
  only_if { http_code.include? '200' }
end

log 'Storage installation...' do
  level :info
  not_if { http_code.include? '200' }
end

remote_file "#{Chef::Config['file_cache_path']}/airbyte.zip" do
  source node['metadata']['common']['storage_url'] + node['airbyte']['bin_path']
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  not_if { http_code.include? '200' }
end

archive_file "#{Chef::Config['file_cache_path']}/airbyte.zip" do
  destination node['airbyte']['dir']
  action :extract
  not_if { http_code.include? '200' }
end

file "#{node['airbyte']['dir']}/#{node['airbyte']['run_script']}" do
  mode '755'
end

systemd_unit 'airbyte.service' do
  content({ Unit: {
            Description: 'Airbyte',
            After: 'network.target',
          },
          Service: {
            User: node['airbyte']['user'],
            WorkingDirectory: "#{node['airbyte']['dir']}",
            ExecStart: "#{node['airbyte']['dir']}/#{node['airbyte']['run_script']}",
          },
          Install: {
            WantedBy: 'multi-user.target',
          } })
  action [:create, :enable, :start]
end

include_recipe 'airbyte::ssl'

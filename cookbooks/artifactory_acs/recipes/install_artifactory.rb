#
# Cookbook Name:: artifactory_acs
# Recipe:: install artifactory
#
# Copyright 2020
#
# All rights reserved - Do Not Redistribute
#

# preconfiguration
user node['artifactory']['user'] do
  comment 'artifactory system user'
  system  true
  shell   '/bin/false'
  action  :create
end

group node['artifactory']['group'] do
  comment 'artifactory system group'
  system  true
  action  :create 
  members node['artifactory']['user']
end

directory "#{Chef::Config['file_cache_path']}/artifactory" do
  owner     node['artifactory']['user']
  group     node['artifactory']['group']
  recursive true
  action    :create
end

http_code = `curl -s -o /dev/null -w "%{http_code}" https://releases.jfrog.io/`
node.default['http_code'] = http_code

log "Source URL returned code: #{http_code}" do
  level :info
end

log 'Standard installation...' do
  level :info
  only_if { http_code.include?('200') }
end

# remote_file "#{Chef::Config['file_cache_path']}/artifactory.deb" do
#   source node['source_url']
#   owner 'root'
#   group 'root'
#   mode '0755'
#   action :create
#   only_if { http_code.include?('200') }
# end

# dpkg_package "#{Chef::Config['file_cache_path']}/artifactory.deb" do
#   action :install
#   only_if { http_code.include?('200') }
# end

execute 'add jfrog repo' do
  command 'echo "deb https://releases.jfrog.io/artifactory/artifactory-debs xenial main" | tee -a /etc/apt/sources.list.d/artifactory.list &&' \
          'curl -fsSL  https://releases.jfrog.io/artifactory/api/gpg/key/public| gpg --dearmor -o /etc/apt/trusted.gpg.d/artifactory.gpg'
  action :run
  only_if { http_code.include?('200') }
  not_if 'grep -q "https://releases.jfrog.io/artifactory/artifactory-debs" /etc/apt/sources.list.d/artifactory.list'
end

apt_update 'update all' do
  ignore_failure true
  action :update
  only_if { http_code.include?('200') }
end

package 'net-tools' do
  action :install
  only_if { http_code.include?('200') }
end

package 'jfrog-artifactory-oss' do
  action :install
  version node['artifactory']['version']
  only_if { http_code.include?('200') }
end

log 'Storage installation...' do
  level :info
  not_if { http_code.include?('200') }
end

remote_file "#{Chef::Config['file_cache_path']}/artifactory.deb" do
  source node['metadata']['common']['storage_url'] + node['bin_path']
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  not_if { http_code.include?('200') }
end

package 'net-tools' do
  action :install
  not_if { http_code.include?('200') }
end

dpkg_package "#{Chef::Config['file_cache_path']}/artifactory.deb" do
  action :install
  not_if { http_code.include?('200') }
end

service 'artifactory' do
  action :start
end

#
# Cookbook Name:: docker_registry_acs
# Recipe:: default
#
# Copyright:: 2020, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'docker_registry'
  action :nothing
end.run_action(:update)

%W(
  #{node['docker']['registry']['backup']['dir']}
  #{node['docker']['registry']['base']['dir']}
  #{node['docker']['registry']['cache']['dir']}
  #{node['docker']['registry']['base']['dir']}/conf
).each do |path|
  directory path do
    owner 'root'
    group 'root'
    mode '0755'
    action :create
    recursive true
  end
end

# log node["metadata"] do
#   level :info
# end

include_recipe 'docker_acs::install_docker'

packages = %w(
  pass
  apache2-utils
  httpie
)

package packages do
  action :install
end

packet_link = node['docker']['registry']['download_url']
http_code = `curl -L -s -o /dev/null -w "%{http_code}" #{packet_link}`
node.default['http_code'] = http_code

log "Source URL returned code: #{http_code}" do
  level :info
end

log 'Standard installation...' do
  level :info
  only_if { http_code.include?('200') }
end

remote_file '/usr/local/bin/docker-compose' do
  source "#{node['docker']['registry']['download_url']}"
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  only_if { http_code.include?('200') }
end  

log 'Storage installation...' do
  level :info
  not_if { http_code.include?('200') }
end

remote_file '/usr/local/bin/docker-compose' do
  source node['metadata']['common']['storage_url'] + node['docker']['registry']['bin_path']
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  not_if { http_code.include?('200') }
end

link "#{node['docker']['registry']['base']['dir']}/docker-compose" do
  to '/usr/local/bin/docker-compose'
end  

template "#{node['docker']['registry']['base']['dir']}/docker-compose.yaml" do
  source 'docker-compose.yaml.erb'
  owner 'root'
  group 'root'
  mode '0755'
  action :create
end

# data_interface_datics 'datics' do
#   service 'docker_registry'
#   action :push
# end

htpswd_cmd = "htpasswd -Bbc #{node['docker']['registry']['base']['dir']}/conf/registry.htpasswd admin #{node['metadata']['docker_registry']['login_password']}"
execute 'create_eo_account' do
  sensitive true
  command htpswd_cmd
  creates "#{node['docker']['registry']['base']['dir']}/conf/registry.htpasswd"
end

# run docker-registry
execute 'run docker compose' do
  cwd "#{node['docker']['registry']['base']['dir']}"
  user 'root'
  command './docker-compose up -d'
  action :run
end

include_recipe 'docker_registry_acs::ssl'

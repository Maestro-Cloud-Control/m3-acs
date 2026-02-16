#
# Cookbook:: redmine
# Recipe:: default
#
# Copyright:: 2024, The Authors, All Rights Reserved.

eporch2_meta_data 'redmine' do
  action :nothing
end.run_action(:update)

apt_update 'update' do
  ignore_failure true
  action :update
end

user 'redmine' do
  comment 'User created for Redmine app'
  system true
  shell '/bin/sh'
  action :create
end

packet_link = node['redmine']['release_url']
http_code = `curl -s -o /dev/null -w "%{http_code}" #{packet_link}`
node.default['http_code'] = http_code

log "Source URL returned code: #{http_code}" do
  level :info
end

log 'Standard installation...' do
  level :info
  only_if { http_code.include?('200') }
end
remote_file node['redmine']['tmp_file_path'] do
  source node['redmine']['release_url']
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
remote_file node['redmine']['tmp_file_path'] do
  source node['metadata']['common']['storage_url'] + node['redmine']['bin_path']
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  not_if { http_code.include?('200') }
end

archive_file node['redmine']['tmp_file_path'] do
  destination '/opt/redmine/'
end

execute 'copy config file' do
  command 'cp database.yml.example database.yml'
  cwd "/opt/redmine/redmine-#{node['redmine']['version']}/config"
  action :run
end

file "/opt/redmine/redmine-#{node['redmine']['version']}/config/database.yml" do
  content 'production:
  adapter: sqlite3
  database: db/redmine.sqlite3'
  owner 'root'
  group 'root'
  mode '0755'
  action :create
end

execute 'set ownership' do
  command 'chown -R redmine:redmine /opt/redmine'
  action :run
end

execute 'set permissions' do
  command 'mkdir -p tmp tmp/pdf public/plugin_assets;
  chown -R redmine:redmine files log tmp public/plugin_assets;
  chmod -R 755 files log tmp public/plugin_assets'
  cwd "/opt/redmine/redmine-#{node['redmine']['version']}"
  action :run
end

package 'bundler' do
  action :install
end

execute 'config bundle' do
  command 'bundle config set --local path \'vendor/bundle\'; ' \
          'bundle install; ' \
          'bundle exec rake generate_secret_token; ' \
          'RAILS_ENV=production bundle exec rake db:migrate; ' \
          'RAILS_ENV=production REDMINE_LANG=en bundle exec rake redmine:load_default_data; ' \
          'bundle exec rails server -e production -d'
  cwd "/opt/redmine/redmine-#{node['redmine']['version']}"
  user 'redmine'
  action :run
end

include_recipe 'redmine::ssl'

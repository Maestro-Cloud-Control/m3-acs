#
# Cookbook:: bareos
# Recipe:: default
#
# Copyright:: 2024, The Authors, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'bareos_server'
  action :nothing
end.run_action(:update)

reposcript_link = node['bareos']['reposcript']
http_code = `curl -s -o /dev/null -w "%{http_code}" #{reposcript_link}`
node.default['http_code'] = http_code

log "Source URL returned code: #{http_code}" do
  level :info
end

log 'Standard installation...' do
  level :info
  only_if { http_code.include?('200') }
end

remote_file "#{Chef::Config['file_cache_path']}/add_bareos_repositories.sh" do
  source node['bareos']['reposcript']
  mode '0755'
  action :create
  only_if { http_code.include?('200') }
end

log 'Storage installation...' do
  level :info
  not_if { http_code.include?('200') }
end

remote_file "#{Chef::Config['file_cache_path']}/add_bareos_repositories.sh" do
  source node['metadata']['common']['storage_url'] + node['bareos']['bin_path']
  mode '0755'
  action :create
  not_if { http_code.include?('200') }
end

execute 'bareos repository' do
  command "#{Chef::Config['file_cache_path']}/add_bareos_repositories.sh"
  action :run
  only_if { !::File.exist?('/etc/apt/sources.list.d/bareos.sources') }
end

remote_file '/etc/pki/rpm-gpg/PGDG-RPM-GPG-KEY' do
  source 'https://download.postgresql.org/pub/repos/yum/keys/PGDG-RPM-GPG-KEY-RHEL'
  sensitive true
end

# Add PostgreSQL 14 repository
yum_repository 'PostgreSQL 14' do
  repositoryid 'pgdg14'
  description 'PostgreSQL 14 Repository'
  baseurl 'https://download.postgresql.org/pub/repos/yum/14/redhat/rhel-$releasever-$basearch'
  gpgcheck true
  gpgkey 'file:///etc/pki/rpm-gpg/PGDG-RPM-GPG-KEY'
  enabled true
  action :create
end

# Disable the default PostgreSQL module (RHEL/CentOS AppStream)
execute 'disable PostgreSQL module' do
  command 'dnf module disable -y postgresql'
  not_if 'dnf module list postgresql | grep -q disabled'
  ignore_failure true
  live_stream true
end

package ['wget'] do
  action :install
end

# Disable the default PostgreSQL module (RHEL/CentOS AppStream)
remote_file '/tmp/libicu-60.3-2.el8_1.x86_64.rpm' do
  source 'https://rpmfind.net/linux/almalinux/8.10/BaseOS/x86_64/os/Packages/libicu-60.3-2.el8_1.x86_64.rpm'
  action :create
end

dnf_package 'libicu' do
  source '/tmp/libicu-60.3-2.el8_1.x86_64.rpm'
  action :install
end

apt_update 'update_all' do
  ignore_failure true
  action :update
end

packages = %w(
  postgresql
  bareos
  bareos-webui
)

package packages do
  action :install
end

# bash 'bareos db preparing' do
#   user 'postgres'
#   code "#{node['bareos']['cript_dir']}create_bareos_database && " \
#   "#{node['bareos']['cript_dir']}make_bareos_tables && " \
#   "#{node['bareos']['cript_dir']}update_bareos_tables && " \
#   "#{node['bareos']['cript_dir']}grant_bareos_privileges "
#   not_if "runuser -l postgres -c 'psql -c \\l |grep bareos'"
# end

service 'bareos-dir' do
  action [:enable, :start]
end

service 'bareos-sd' do
  action [:enable, :start]
end

service 'bareos-fd' do
  action [:enable, :start]
end

service 'apache2' do
  action [:enable, :start]
end

bash 'php-fpm support' do
  code "a2enmod proxy_fcgi setenvif && " \
  "a2enconf php8.1-fpm"
end

template "/etc/bareos/bareos-dir.d/console/admin.conf" do
  source 'admin.conf.erb'
  owner  'bareos'
  group  'bareos'
  mode   '0600'
  sensitive true
  action :create
  variables(
    :password => node['metadata']['bareos_server']['webui_password']
  )
  notifies :restart, 'service[apache2]'
end

execute 'bconsole reload' do
  command 'echo reload | bconsole'
  action :nothing
end

execute 'change console password' do
  command "sed -i '/Password /s/ =.*$/ = #{node['metadata']['bareos_server']['bconsole_admin_password']}/' /etc/bareos/bareos-dir.d/director/bareos-dir.conf"
  sensitive true
  action :run
end

template "/etc/bareos/bconsole.conf" do
  source 'bconsole.conf.erb'
  owner  'bareos'
  group  'bareos'
  mode   '0600'
  sensitive true
  action :create
  variables(
    :bconsole_password =>     "#{node['metadata']['bareos_server']['bconsole_admin_password']}",
    :api_user =>              "#{node['bareos']['bconsole_restapi']['user']}",
    :api_password =>          "#{node['metadata']['bareos_server']['bconsole_restapi_password']}"
  )
end

template "/etc/bareos/bareos-dir.d/console/bconsole_restapi.conf" do
  source 'bconsole_restapi.conf.erb'
  owner  'bareos'
  group  'bareos'
  mode   '0600'
  sensitive true
  action :create
  variables(
    :api_user =>              "#{node['bareos']['bconsole_restapi']['user']}",
    :api_password =>          "#{node['metadata']['bareos_server']['bconsole_restapi_password']}"
  )
  notifies :restart, 'service[bareos-dir]'
end

execute 'change listen port from 80 to bareos port' do
  command "sed -i 's/Listen 80/Listen #{node['bareos']['port']}/g' /etc/apache2/ports.conf; "               +
  "sed -i 's/*:80/*:#{node['bareos']['port']}/g' /etc/apache2/sites-available/000-default.conf; " +
  'sed -i  \'s|/var/www/html|/usr/share/bareos-webui/public|g\' /etc/apache2/sites-available/000-default.conf '
  action :run
end

service 'apache2' do
  action :stop
end

include_recipe 'bareos::ssl'

service 'apache2' do
  action :start
end

ruby_block 'wait for service start' do
  block do
    sleep(10)
  end
  action :run
end

tag('backup')
node.force_override['bareos_bak']['password'] = (0...8).map { (65 + rand(26)).chr }.join

include_recipe 'bareos::rest_api'
include_recipe 'bareos::update_jobdefs'

eporch2_meta_data 'meta_data' do
  name 'clients'
  action :nothing
end.run_action(:update)

if node['metadata']['clients'].nil? || node['metadata']['clients'].empty?
  Chef::Log.info('==> clients is empty')
else
  clients_json = node['metadata']['clients'].to_json
  clients = JSON.parse(clients_json)

  clients.each do |client_id, client_data|
    client_info = JSON.parse(client_data)
    client_fqdn = client_info['client_fqdn']
    password = client_info['password']
    role_name = client_info['role']

    template "/etc/bareos/bareos-dir.d/client/#{client_id}.conf" do
      source 'client-fd.conf.erb'
      owner  'bareos'
      group  'bareos'
      mode   '0600'
      sensitive true
      action :create
      variables(
        :client_id =>     "#{client_id}",
        :address =>       "#{client_fqdn}",
        :password =>      "#{password}"
      )
      notifies :run, 'execute[bconsole reload]', :immediately
    end

    template "/etc/bareos/bareos-dir.d/job/#{role_name}-#{client_id}-backup.conf" do
      source 'backup-job.conf.erb'
      owner  'bareos'
      group  'bareos'
      mode   '0600'
      action :create
      variables(
        :client_id =>     "#{client_id}",
        :role_name =>     "#{role_name}"
      )
      notifies :run, 'execute[bconsole reload]', :immediately
    end

    template "/etc/bareos/bareos-dir.d/job/#{role_name}-#{client_id}-restore.conf" do
      source 'restore-job.conf.erb'
      owner  'bareos'
      group  'bareos'
      mode   '0600'
      action :create
      variables(
        :client_id =>     "#{client_id}",
        :role_name =>     "#{role_name}"
      )
      notifies :run, 'execute[bconsole reload]', :immediately
    end
  end
end

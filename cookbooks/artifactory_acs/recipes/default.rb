#
# Cookbook Name:: artifactory_acs
# Recipe:: default
#
# Copyright 2020
#
# All rights reserved - Do Not Redistribute
#

require 'digest'
require 'securerandom'
require 'chef/http'
require 'base64'

eporch2_meta_data 'meta_data' do
  name 'artifactory'
  action :nothing
end.run_action(:update)

include_recipe 'corretto-java'
include_recipe 'artifactory_acs::install_artifactory'

http_request 'HEAD http://localhost:8081/' do
  url         'http://localhost:8081/'
  action      :head
  retries     20
  retry_delay 30
end

unless ::File.exist?("#{Chef::Config['file_cache_path']}/artifactory/artifactory.security.xml")
  admin_password = node['metadata']['artifactory']['login_password']
  admin_salt = SecureRandom.hex(8)
  admin_crypted_pass = Digest::MD5.hexdigest(admin_password + '{' + admin_salt + '}')

  template '/root/export_settings.json' do
    source 'export_settings.json.erb'
    owner 'root'
    group 'root'
    mode '0755'
    variables(
      backup_dir: '/tmp/backups'
    )
    action :create_if_missing
    sensitive true
  end

  template '/root/import_settings.json' do
    source 'import_settings.json.erb'
    owner 'root'
    group 'root'
    mode '0755'
    variables(
      backup_dir: '/tmp/backups'
    )
    action :create_if_missing
    sensitive true
  end

  template '/root/backup.sh' do
    source 'backup.sh.erb'
    owner 'root'
    group 'root'
    mode '0755'
    action :create_if_missing
    sensitive true
  end

  template '/root/restore.sh' do
    source 'restore.sh.erb'
    owner 'root'
    group 'root'
    mode '0755'
    action :create_if_missing
    sensitive true
  end

  artifactory_acs_configure_artifactory_admin_users 'configure_artifactory_admin_users' do
    retries             10
    retry_delay         30
    admin_crypted_pass  admin_crypted_pass
    admin_salt          admin_salt
    action              :configure
    # action            :nothing
    not_if              { node['artifactory']['status'] == 'configured' }
  end

  ruby_block 'create_backup_api_key' do
    block do
      require 'chef/http'
      require 'base64'
      http = Chef::HTTP.new('http://localhost:8081/artifactory/api/security/apiKey')
      headers = { 
        'Authorization' => "Basic #{Base64.strict_encode64("admin:#{node['metadata']['artifactory']['login_password']}")}"
      }
      max_retries = 5
      retry_delay = 5 # seconds
      max_retries.times do |attempt|
        begin
          response = http.post('/', '', headers)
          File.open('/root/backup_key', 'w') do |file|
            file.write(response)
          end
          break # If the request was successful, exit the loop
        rescue => e
          Chef::Log.warn("Attempt #{attempt + 1} failed with error: #{e.message} and head: #{headers}")
          sleep(retry_delay) if attempt < max_retries - 1 # Don't sleep after the last attempt
        end
      end
    end
    action :run
  end
end

include_recipe 'artifactory_acs::ssl'

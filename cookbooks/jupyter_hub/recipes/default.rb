#
# Cookbook:: jupyter_hub
# Recipe:: default
#
# Copyright:: 2024, All Rights Reserved.

require 'openssl'

eporch2_meta_data 'meta_data' do
  name 'jupyter_hub'
  action :nothing
end.run_action(:update)

include_recipe 'jupyter_hub::ssl'

%w(
  python3-pip
  jupyterhub
  openssl
).each do |pkg|
  package pkg do
    action :install
    timeout 1500
  end
end

# password = node['metadata']['jupyter_hub']['login_password']
# salt = OpenSSL::Random.random_bytes(32)
# iterations = 25000

# shadow_hash = OpenSSL::PKCS5.pbkdf2_hmac(
#   password,
#   salt,
#   iterations,
#   128,
#   OpenSSL::Digest::SHA512.new
# ).unpack('H*').first
# salt_value = salt.unpack('H*').first

user node['jupyter']['hub']['login_username'] do
  comment     'User to login into the application via the ui interface'
  home        node['jupyter']['hub']['home']['dir']
  shell       '/bin/bash'
  password    ''
  # password    shadow_hash
  # salt        salt_value
  # iterations  iterations
  manage_home true
  action      :create
end

# echo "#{node['jupyter']['hub']['login_username']}:#{node['metadata']['jupyter_hub']['login_password']}" | chpasswds
bash 'Unlock the password for login' do
  code <<-EOH
    usermod --password $(echo "#{node['metadata']['jupyter_hub']['login_password']}" | openssl passwd -1 -stdin) #{node['jupyter']['hub']['login_username']}
  EOH
end

# Grant sudo privileges to the user
group 'sudo' do
  members node['jupyter']['hub']['login_username']
  action  :modify
  append  true
end

file "#{node['jupyter']['hub']['conf']['dir']}/jupyterhub_config.d/01-external-access.py" do
  content "c.JupyterHub.hub_ip = '0.0.0.0'"
  mode    '0644'
  owner   'root'
  group   'root'
end

service 'jupyterhub' do
  action :restart
end
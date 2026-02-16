#
# Cookbook:: chef_epc
# Recipe:: default
#
# Copyright:: 2023, All Rights Reserved.

eporch2_meta_data 'chef_epc' do
  name 'chef_epc'
  action :nothing
end.run_action(:update)


http_code = `curl -s -o /dev/null -w "%{http_code}" https://packages.chef.io/files/stable/chef-server/#{node['chef']['epc']['version']}/ubuntu/22.04/`
node.default['http_code'] = http_code

log "Source URL returned code: #{http_code}" do
  level :info
end

log node['metadata'] do
  level :info
end

log 'Standard installation...' do
  level :info
  only_if { http_code.include?('200') }
end

remote_file '/tmp/chef-server.deb' do
  source node['chef']['epc']['package']['source']
  action :create
  only_if { http_code.include? '200' }
end

log 'Storage installation...' do
  level :info
  not_if { http_code.include?('200') }
end

remote_file '/tmp/chef-server.deb' do
  source node['metadata']['common']['storage_url'] + node['chef']['epc']['bin_path']
  action :create
  not_if { http_code.include? '200' }
end

dpkg_package 'chef-server.deb' do
  source '/tmp/chef-server.deb'
  action :install
end

directory node['chef']['epc']['conf']['dir'] do
  owner 'root'
  group 'root'
  mode '0755'
  action :create
end

log node['metadata']['chef_epc'] do
  level :info
end

# set value of chef conf 
if node['metadata']['chef_epc']['domain_name'].empty?
  api_fqdn = node['hostname']
  path_to_ssl_certificate = '/var/opt/opscode/nginx/ca/fullchain.pem'
  path_to_ssl_certificate_key = '/var/opt/opscode/nginx/ca/privkey.pem'
else
  api_fqdn = node['metadata']['chef_epc']['domain_name']
  path_to_ssl_certificate = "/etc/letsencrypt/live/#{node['metadata']['chef_epc']['domain_name']}/fullchain.pem"
  path_to_ssl_certificate_key = "/etc/letsencrypt/live/#{node['metadata']['chef_epc']['domain_name']}/privkey.pem"

  package 'snapd' do
    action :install
  end
  
  # Ensure snapd service is enabled and started
  service 'snapd' do
    action [:enable, :start]
  end
  
  # Install Certbot using snap in classic mode
  execute 'install_certbot' do
    command 'snap install --classic certbot'
    action :run
  end

  bash 'generate ssl cert via certbot' do
    code <<-EOH
      certbot certonly --standalone -n --domains #{node['metadata']['chef_epc']['domain_name']} --agree-tos --register-unsafely-without-email
    EOH
    action :run
  end
end

log 'Shows data 0' do
  message "path: #{path_to_ssl_certificate} " \
  "path_ssl: #{path_to_ssl_certificate_key} "
  level :info
end

configure_chef_server 'configure_chef_server' do
  api_fqdn                      api_fqdn
  path_to_ssl_certificate       path_to_ssl_certificate
  path_to_ssl_certificate_key   path_to_ssl_certificate_key
  action                        :configure
  not_if                        { node['chef']['epc']['conf']['status'] == 'configured' }
end

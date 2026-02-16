#
# Cookbook:: wordpress
# Recipe:: default
#
# Copyright:: 2024, The Authors, All Rights Reserved.

eporch2_meta_data 'wordpress' do
  action :nothing
end.run_action(:update)

apt_update 'update' do
  action :update
end

include_recipe 'lamp::apache'
include_recipe 'lamp::php'
include_recipe 'lamp::mysql'
include_recipe 'wordpress::ssl'

packages = %w(
  php-bcmath
  php-curl
  php-gd
  php-imagick
  php-mbstring
  php-xml
  php-xmlrpc
  php-soap
  php-intl
  php-zip
)

package packages do
  action :install
end

apache2_module "rewrite"

packet_link = node['wordpress']['source']
http_code = `curl -s -o /dev/null -w "%{http_code}" #{packet_link}`
node.default['http_code'] = http_code

log "Source URL returned code: #{http_code}" do
  level :info
end

log 'Standard installation...' do
  level :info
  only_if { http_code.include?('200') }
end
remote_file '/tmp/wordpress.tar.gz' do
  source node['wordpress']['source']
  mode '0644'
  action :create
  only_if { http_code.include?('200') }
end

log 'Storage installation...' do
  level :info
  not_if { http_code.include?('200') }
end
remote_file '/tmp/wordpress.tar.gz' do
  source node['metadata']['common']['storage_url'] + node['wordpress']['bin_path']
  mode '0644'
  action :create
  not_if { http_code.include?('200') }
end

bash 'install_wordpress' do
  user 'root'
  cwd '/tmp'
  code 'tar -xvzf wordpress.tar.gz; ' \
  'touch /tmp/wordpress/.htaccess; ' \
  'cp /tmp/wordpress/wp-config-sample.php /tmp/wordpress/wp-config.php; ' \
  'mkdir /tmp/wordpress/wp-content/upgrade; ' \
  "rm #{node['apache2']['dir']}/index.html; " \
  "cp -a /tmp/wordpress/. #{node['apache2']['dir']}; " \
  "chown -R www-data:www-data #{node['apache2']['dir']}; " \
  "find #{node['apache2']['dir']} -type d -exec chmod 750 {} \\; ;" \
  "find #{node['apache2']['dir']} -type f -exec chmod 640 {} \\; "
  only_if { !::File.exist?("#{node['apache2']['dir']}/index.php") }
end

template "#{node['apache2']['dir']}/wp-config.php" do
  source 'wp-config.php.erb'
  owner  'www-data'
  group  'www-data'
  mode   '0640'
  sensitive true
  action :create
  variables(
    :DB_USER =>     node['metadata']['lamp']['mysql_username'],
    :DB_HOST =>     node['mysql']['host'],
    :DB_PASSWORD => node['metadata']['lamp']['mysql_user_password'],
    :DB_NAME =>     node['metadata']['lamp']['mysql_db_name']
  )
end

remote_file "tmp/wp-salt.txt" do
  source 'https://api.wordpress.org/secret-key/1.1/salt/'
  mode '0640'
  action :create
end

bash 'append_salt' do
  user 'root'
  cwd '/tmp'
  code "sed -i '50 r wp-salt.txt' /var/www/html/wp-config.php"
  not_if "grep -q 'NONCE_SALT' #{node[:apache2][:dir]}/wp-config.php"
end

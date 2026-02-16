#
# Cookbook:: lamp
# Recipe:: php
#
# Copyright:: 2023, All Rights Reserved.

include_recipe 'php'

service 'apache2' do
  action :nothing
end

packages = %w(
  php-pear
  libapache2-mod-php
  php-mysql
)

package packages do
  action   :install
  timeout  1500
  notifies :restart, "service[apache2]"
end

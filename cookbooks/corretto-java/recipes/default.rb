#
# Cookbook:: corretto-java
# Recipe:: default
#
# Copyright:: 2020, All Rights Reserved.

# download aws corretto

java_version = node['corretto-java']['version']
node.default['java']['jdk_version'] = java_version
http_code = `curl -s -o /dev/null -w "%{http_code}" https://aws.amazon.com/corretto/`
node.default['http_code'] = http_code

log "Source URL returned code: #{http_code}" do
  level :info
end

log 'Standard installation...' do
  level :info
  only_if { http_code.include?('200') }
end

remote_file "download_aws_corretto_#{java_version}" do
  source        node['corretto-java'][java_version]['download_url']
  path          "#{node['corretto-java']['tmp_folder']}/#{node['corretto-java'][java_version]['package_name']}"
  mode          0644
  # checksum      node['corretto-java'][java_version]['package_checksum']
  action :create_if_missing
  only_if { http_code.include?('200') }
end

log 'Storage installation...' do
  level :info
  not_if { http_code.include?('200') }
end

remote_file "download_aws_corretto_#{java_version}" do
  source        node['metadata']['common']['storage_url'] + node['bin_path'] + node['corretto-java'][java_version]['package_name']
  path          "#{node['corretto-java']['tmp_folder']}/#{node['corretto-java'][java_version]['package_name']}"
  mode          0644
  # checksum      node['corretto-java'][java_version]['package_checksum']
  action :create_if_missing
  not_if { http_code.include?('200') }
end

# install aws corretto
case node['platform']
when 'debian', 'ubuntu'
  package 'java-common' do
    action :install
  end
  dpkg_package node['corretto-java'][java_version]['package_name'] do
    source        "#{node['corretto-java']['tmp_folder']}/#{node['corretto-java'][java_version]['package_name']}"
    action        :install
  end
when 'redhat', 'centos', 'fedora', 'oracle'
  rpm_package node['corretto-java'][java_version]['package_name'] do
    source        "#{node['corretto-java']['tmp_folder']}/#{node['corretto-java'][java_version]['package_name']}"
    action        :install
  end
when 'windows'
  windows_package node['corretto-java'][java_version]['package_name'] do
    source         "#{node['corretto-java']['tmp_folder']}\\#{node['corretto-java'][java_version]['package_name']}"
    action         :install
    installer_type :msi
  end

  windows_path '%JAVA_HOME%\\bin' do
    action :add
  end
end

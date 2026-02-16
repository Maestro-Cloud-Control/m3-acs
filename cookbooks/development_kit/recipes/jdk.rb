#
# Cookbook:: development_kit
# Recipe:: jdk
#
# Copyright:: 2024, All Rights Reserved.

if node['java_version'].nil?
  package 'default-jdk' do
    action :install
  end
else
  Chef::Log.info("java version #{node['java_version']} overridden by maestro-cli command")

  openjdk_install "#{node['java_version']}"
end

case node['build_automation_tool']
when 'maven'
  include_recipe "maven::default"
when 'gradle'
  snap_package 'gradle' do
    channel 'stable'
    action :install
  end
when 'ant'
  package 'ant' do
    action :install
  end
end

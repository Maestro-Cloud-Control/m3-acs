#
# Cookbook:: development_kit
# Recipe:: python
#
# Copyright:: 2024, All Rights Reserved.

%w(
  python3-pip
  build-essential 
  libssl-dev 
  libffi-dev 
  python3-dev
  python3-venv
).each do |pkg|
  package pkg do
    action :install
    timeout 1500
  end
end

directory "#{node['python']['venv']['path']}" do
  action :create
end

execute 'create virtual environment' do
  command "python3 -m venv #{node['python']['venv']['path']}"
  action  :run
  not_if  { node['python']['venv']['status'] == 'created' }
end

node.normal['python']['venv']['status'] = 'created'



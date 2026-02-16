#
# Cookbook:: apm_server
# Recipe:: install_repos
#
# Copyright:: 2025, All Rights Reserved.

case node['platform_family']
when 'debian'
  directory '/etc/apt/keyrings' do
    mode '0755'
    owner 'root'
    group 'root'
  end

  remote_file '/etc/apt/keyrings/elastic-8.x.gpg.asc' do
    source 'https://artifacts.elastic.co/GPG-KEY-elasticsearch'
    mode '0644'
    owner 'root'
    group 'root'
  end

  execute 'dearmor elastic gpg key' do
    command 'gpg --dearmor -o /etc/apt/keyrings/elastic-8.x.gpg /etc/apt/keyrings/elastic-8.x.gpg.asc'
    not_if { ::File.exist?('/etc/apt/keyrings/elastic-8.x.gpg') }
  end

  file '/etc/apt/sources.list.d/elastic-8.x.list' do
    content "deb [signed-by=/etc/apt/keyrings/elastic-8.x.gpg] https://artifacts.elastic.co/packages/8.x/apt stable main\n"
    owner 'root'
    group 'root'
    mode '0644'
  end

  apt_update 'after_elastic_repo' do
    action :update
  end

when 'rhel'
  yum_repository 'elasticsearch' do
    description 'Elasticsearch repository for 8.x packages'
    baseurl 'https://artifacts.elastic.co/packages/8.x/yum'
    gpgcheck true
    gpgkey 'https://artifacts.elastic.co/GPG-KEY-elasticsearch'
    enabled true
    action :create
  end

  execute 'yum_update' do
    command 'yum -y update'
    action :run
  end

  package 'java-11-openjdk' do
    action :install
  end

  # Enable the repository temporarily for installation
  # execute 'enable elasticsearch repo for installation' do
  #   command 'yum-config-manager --enable elasticsearch'
  #   action :run
  # end
end

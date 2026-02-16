#
# Cookbook:: postgresql_cluster
# Recipe:: install_postgresql
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Install required packages
package ['wget'] do
  action :install
end

case node['platform_family']
when 'rhel', 'fedora'
  # Add PostgreSQL 14 repository
  yum_repository 'PostgreSQL 14' do
    repositoryid 'pgdg14'
    description 'PostgreSQL 14 Repository'
    baseurl 'https://download.postgresql.org/pub/repos/yum/14/redhat/rhel-$releasever-$basearch'
    gpgcheck true
    gpgkey 'https://download.postgresql.org/pub/repos/yum/keys/PGDG-RPM-GPG-KEY-RHEL'
    enabled true
    action :create
  end

  # Disable the default PostgreSQL module (RHEL/CentOS AppStream)
  execute 'disable PostgreSQL module' do
    command 'dnf module disable -y postgresql'
    ignore_failure true
    live_stream true
  end

  # Install libicu dependency (for some RHEL versions)
  remote_file node['postgresql']['libicu_path'] do
    source node['postgresql']['libicu_url']
    action :create
    only_if { platform?('redhat', 'centos') && node['platform_version'].to_f >= 8.0 }
  end

  dnf_package 'libicu' do
    source node['postgresql']['libicu_path']
    action :install
    only_if { platform?('redhat', 'centos') && node['platform_version'].to_f >= 8.0 }
  end

  # Install PostgreSQL server and client
  package ['postgresql14-server', 'postgresql14'] do
    action :install
  end

  directory '/var/log/postgresql' do
    owner 'postgres'
    group 'postgres'
    mode '0755'
    action :create
    recursive true
  end

  # # Enable and start PostgreSQL service
  # systemd_unit "#{node['postgresql']['service_name']}.service" do
  #   ignore_failure true
  #   action [:enable, :start]
  # end

else
  apt_update 'update' do
    action :update
  end

  # Install PostgreSQL server and client
  package ['postgresql-14', 'postgresql-client-14'] do
    action :install
  end

    # Enable and start PostgreSQL service
  systemd_unit "#{node['postgresql']['service_name']}.service" do
    action [:enable, :start]
  end
end

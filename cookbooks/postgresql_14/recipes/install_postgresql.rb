#
# Cookbook:: postgresql
# Recipe:: install_postgresql
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Create postgres group
group node['postgresql']['group'] do
  system true
  action :create
end

pg_version = node['postgresql']['version']

# Create postgres user
user node['postgresql']['user'] do
  comment 'PostgreSQL Server'
  group node['postgresql']['group']
  system true
  shell '/bin/bash'
  home node['postgresql']['pgsql_dir']
  action :create
end

if node['metadata']['postgresql']['add_data_volume'] == 'true'
  mount_path node['postgresql']['pgsql_dir'] do
    device node['postgresql']['data_device_name']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['postgresql']['user']
    group node['postgresql']['group']
    action :mount
    only_if { ::File.exist?(node['postgresql']['data_device_name']) }
  end

  mount_path node['postgresql']['wal_dir'] do
    device node['postgresql']['wal_device_name']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['postgresql']['user']
    group node['postgresql']['group']
    success_attribute true
    action :mount
    only_if { ::File.exist?(node['postgresql']['wal_device_name']) }
  end

  execute 'change_pgsql_dir_ownership' do
    command "chown -R #{node['postgresql']['user']}:#{node['postgresql']['group']} #{node['postgresql']['pgsql_dir']}"
    action :run
    only_if "mountpoint -q #{node['postgresql']['pgsql_dir']}"
  end
end

case node['platform_family']
  when 'rhel', 'fedora'
    # Add PostgreSQL repository for selected version
  yum_repository "PostgreSQL #{pg_version}" do
    repositoryid "pgdg#{pg_version}"
    description "PostgreSQL #{pg_version} Repository"
    baseurl "https://download.postgresql.org/pub/repos/yum/#{pg_version}/redhat/rhel-$releasever-$basearch"
    gpgcheck true
    gpgkey 'https://download.postgresql.org/pub/repos/yum/keys/PGDG-RPM-GPG-KEY-RHEL'
    enabled true
    action :create
  end

  # Disable the default PostgreSQL module (RHEL/CentOS AppStream)
  execute 'disable PostgreSQL module' do
    command 'dnf module disable -y postgresql'
    not_if 'dnf module list postgresql | grep -q disabled'
    ignore_failure true
    live_stream true
  end

  remote_file '/tmp/libicu.rpm' do
    source node['postgresql']['libicu_url']
    action :create
  end

  dnf_package 'libicu' do
    source '/tmp/libicu.rpm'
    action :install
  end

  # Install PostgreSQL server and client (versioned packages)
  package ["postgresql#{pg_version}-server", "postgresql#{pg_version}", "postgresql#{pg_version}-contrib"] do
    action :install
  end

  if node['postgresql']['pgaudit']['enabled'] == true
    # Install PostgreSQL audit packages
    package ["postgresql-#{pg_version}-pgaudit", "postgresql-#{pg_version}-pgauditlogtofile"] do
      action :install
    end
  end

when 'debian', 'ubuntu'
  apt_update 'update' do
    action :update
  end

  apt_repository 'postgresql' do
    uri 'http://apt.postgresql.org/pub/repos/apt/'
    components ["main"]
    distribution "#{node['lsb']['codename']}-pgdg"
    key 'https://www.postgresql.org/media/keys/ACCC4CF8.asc'
    action :add
  end

  # Create config directory to prevent auto-initialization during package install
  directory '/etc/postgresql-common/' do
    owner 'root'
    group 'root'
    mode '0755'
    recursive true
    action :create
  end

  # Prevent automatic cluster initialization
  file '/etc/postgresql-common/createcluster.conf' do
    content "create_main_cluster = off\n"
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end

  # Install PostgreSQL server, client, and pg_audit extensions
  packages = [
    "postgresql-#{pg_version}",
    "postgresql-client-#{pg_version}",
    "postgresql-#{pg_version}-pgaudit",
    "postgresql-#{pg_version}-pgauditlogtofile"
  ]
  package packages do
    action :install
  end
end



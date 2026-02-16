group node['postgresql']['group'] do
  system true
  action :create
end

# Create postgres user
user node['postgresql']['user'] do
  comment 'PostgreSQL Server'
  group node['postgresql']['group']
  system true
  shell '/bin/bash'
  home node['postgresql']['pgsql_dir']
  action :create
end

# Mount PostgreSQL data volume if configured
if node['metadata']['powerdns']['add_data_volume'] == 'true'
  mount_path node['postgresql']['pgsql_dir'] do
    device node['powerdns']['data_volume_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner 'postgres'
    group 'postgres'
    action :mount
  end
end

case node['platform_family']
when 'rhel', 'fedora'
  bash "Install EPEL repository" do
    code <<-EOH
      dnf install -y https://dl.fedoraproject.org/pub/epel/epel-release-latest-#{node['platform_version'].split('.').first}.noarch.rpm
      dnf makecache
    EOH
    not_if 'rpm -qa | grep epel-release'
    live_stream true
  end

  yum_repository 'PostgreSQL 14' do
    repositoryid 'pgdg14'
    description 'PostgreSQL 14 Repository'
    baseurl node['postgresql']['yum_repo_url']
    gpgcheck true
    gpgkey node['postgresql']['yum_gpgkey_url']
    enabled true
    action :create
  end

  execute 'disable PostgreSQL module' do
    command 'dnf module disable -y postgresql'
    ignore_failure true
    live_stream true
  end

  package 'libicu'

  package %w(postgresql14-server postgresql14 postgresql14-contrib postgresql14-libs) do
    action :install
  end

  directory '/var/log/postgresql' do
    owner 'postgres'
    group 'postgres'
    mode '0755'
    action :create
    recursive true
  end

  execute 'initialize postgresql database' do
    command "/usr/pgsql-14/bin/initdb -D #{node['postgresql']['data_dir']}"
    user 'postgres'
    action :run
    not_if { ::File.exist?("#{node['postgresql']['data_dir']}/PG_VERSION") }
  end

  service node['postgresql']['service_name'] do
    action [:enable, :start]
  end
else
  apt_update 'update' do
    action :update
  end

  package %w(postgresql-14 postgresql-client-14 postgresql-contrib-14) do
    action :install
  end

  systemd_unit "#{node['postgresql']['service_name']}.service" do
    action [:enable, :start]
  end
end

Chef::Log.info('PostgreSQL 14 installation completed.')

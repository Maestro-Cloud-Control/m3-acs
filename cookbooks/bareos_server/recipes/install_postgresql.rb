case node['platform_family']
when 'rhel', 'fedora'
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
    not_if { ::File.exist?('/var/lib/pgsql/14/data/PG_VERSION') }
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

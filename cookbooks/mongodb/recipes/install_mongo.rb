# Install MongoDB Community Edition or Percona Server for MongoDB based on attribute
use_percona = node['mongodb']['use_percona']

case node['platform_family']
when 'debian'
  apt_package %w(curl gnupg lsb-release) do
    action :install
  end

  if use_percona
    # Install Percona Server for MongoDB
    execute 'install_percona_repo' do
      command 'wget https://repo.percona.com/apt/percona-release_latest.generic_all.deb && dpkg -i percona-release_latest.generic_all.deb'
      not_if { ::File.exist?('/etc/apt/sources.list.d/percona-psmdb-80.list') }
    end

    execute 'setup_percona_psmdb' do
      command "percona-release setup psmdb-#{node['mongodb']['percona']['version'].gsub('.', '')}"
      not_if { ::File.exist?('/etc/apt/sources.list.d/percona-psmdb-80-release.list') }
    end

    apt_update 'update' do
      action :update
    end

    apt_package 'percona-server-mongodb' do
      version node['mongodb']['percona']['minor_version']
      action :install
    end

    apt_package %w(
      percona-server-mongodb-server
      percona-server-mongodb-mongos
      percona-server-mongodb-tools
      percona-server-mongodb-shell
    ) do
      action :install
    end
  else
    # Install MongoDB Community Edition
    apt_repository 'mongodb' do
      uri          'https://repo.mongodb.org/apt/ubuntu'
      distribution "#{node['lsb']['codename']}/mongodb-org/#{node['mongodb']['version']}"
      components   ['multiverse']
      arch         'amd64'
      key          'https://www.mongodb.org/static/pgp/server-8.0.asc'
      action       :add
    end

    apt_update 'update' do
      action :update
    end

    apt_package %w(
      mongodb-org
      mongodb-org-server
      mongodb-org-mongos
      mongodb-org-tools
      mongodb-mongosh
    ) do
      version node['mongodb']['minor_version']
      action :install
    end
  end

when 'rhel', 'fedora'
  sys_version = case node['platform_version']
                when /^8\./
                  8
                when /^9\./
                  9
                else
                  raise "Unsupported RHEL/Fedora version: #{node['platform_version']}"
                end

  if use_percona
    # Install Percona Server for MongoDB
    execute 'install_percona_repo' do
      command 'yum install -y https://repo.percona.com/yum/percona-release-latest.noarch.rpm'
      not_if { ::File.exist?('/etc/yum.repos.d/percona-psmdb-80-release.repo') }
    end

    execute 'setup_percona_psmdb' do
      command "percona-release setup psmdb-#{node['mongodb']['percona']['version'].gsub('.', '')}"
      not_if { ::File.exist?('/etc/yum.repos.d/percona-psmdb-80-release.repo') }
    end

    %w(percona-server-mongodb percona-server-mongodb-server percona-server-mongodb-mongos percona-server-mongodb-tools percona-server-mongodb-shell).each do |pkg|
      package pkg do
        version "#{node['mongodb']['percona']['minor_version']}.#{node['lsb']['codename']}"
        action :install
      end
    end
  else
    # Install MongoDB Community Edition
    yum_repository 'mongodb-org-8.2' do
      description 'MongoDB Repository'
      baseurl "https://repo.mongodb.org/yum/redhat/#{sys_version}/mongodb-org/8.2/x86_64/"
      gpgcheck true
      enabled true
      gpgkey 'https://pgp.mongodb.com/server-8.0.asc'
      action :create
    end

    %w(mongodb-org mongodb-org-database mongodb-org-server mongodb-org-mongos mongodb-org-tools mongodb-org-database-tools-extra).each do |pkg|
      package pkg do
        version node['mongodb']['version']
        action :install
      end
    end
    package 'mongodb-mongosh' do
      action :install
    end
  end
end

if node['metadata']['mongodb']['add_data_volume']
  mount_path node['mongodb']['data_dir'] do
    device node['mongodb']['data_device_name']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['mongodb']['user']
    group node['mongodb']['group']
    action :mount
  end
  mount_path "#{node['mongodb']['data_dir']}/journal" do
    device node['mongodb']['journal_device_name']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['mongodb']['user']
    group node['mongodb']['group']
    action :mount
  end
end

directory node['mongodb']['data_dir'] do
  owner node['mongodb']['user']
  group node['mongodb']['group']
  mode '0700'
  recursive true
  action :create
end

directory "#{node['mongodb']['data_dir']}/journal" do
  owner node['mongodb']['user']
  group node['mongodb']['group']
  mode '0700'
  recursive true
  action :create
end

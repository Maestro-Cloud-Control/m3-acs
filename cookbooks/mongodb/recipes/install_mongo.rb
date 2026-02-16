case node['platform_family']
when 'debian'
  apt_package %w(curl gnupg) do
    action :install
  end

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

when 'rhel', 'fedora'
  sys_version = case node['platform_version']
                when /^8\./
                  8
                when /^9\./
                  9
                else
                  raise "Unsupported RHEL/Fedora version: #{node['platform_version']}"
                end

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



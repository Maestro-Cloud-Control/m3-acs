#
# Cookbook:: minio
# Recipe:: install_prerequisities
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Install prerequisites
case node['platform_family']
  when 'debian'
    package %w[unzip libtool libltdl-dev sharutils curl software-properties-common] do
      action :install
    end
  when 'rhel'
    # package %w[unzip libtool libtool-ltdl-devel sharutils curl] do
    #   action :install
    # end
    log 'RHEL prerequisites installation is skipped...'
end

# Create MinIO user (needed for KES client directories)
user node['minio']['user'] do
  comment node['minio']['usercomm']
  system true
  manage_home false
  action :create
end

# Create MinIO group
group node['minio']['group'] do
  members node['minio']['user']
  action :create
end

# Create MinIO directories
directory node['minio']['dir'] do
  owner node['minio']['user']
  group node['minio']['group']
  mode '0700'
  action :create
  recursive true
end

if node['metadata']['minio']['configure_kes'] == 'true'
  # Create KES user
  user node['minio']['kes']['user'] do
    comment 'KES service user'
    home node['minio']['kes']['home']
    system true
    manage_home false
    shell '/bin/false'
  end

  # Create KES group
  group node['minio']['kes']['group'] do
    members node['minio']['kes']['user']
    action :create
  end

  # Create KES directories
  [
    node['minio']['kes']['config_dir'],
    node['minio']['kes']['tls_dir']
  ].each do |dir|
    directory dir do
      owner node['minio']['kes']['user']
      group node['minio']['kes']['group']
      mode dir.include?('tls') ? '0700' : '0755'
      action :create
      recursive true
    end
  end

  # Create MinIO KES client directories (owned by minio user)
  [
    node['minio']['kes_client']['dir'],
    "#{node['minio']['kes_client']['dir']}/tls"
  ].each do |dir|
    directory dir do
      owner node['minio']['user']
      group node['minio']['group']
      mode dir.include?('tls') ? '0700' : '0755'
      action :create
      recursive true
    end
  end
  
end


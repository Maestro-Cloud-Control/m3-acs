#
# Cookbook:: postgresql_cluster
# Recipe:: mount_add_volume
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Create mount point directory
if File.exist?('/dev/nvme1n1')
  # Create mount point directory with root ownership initially
  directory node['postgresql']['mount_data_path'] do
    owner node['postgresql']['user']
    group node['postgresql']['group']
    mode '0755'
    recursive true
    action :create
  end

  # Format the nvme1n1 device if not already formatted
  execute 'format_nvme1n1' do
    command 'mkfs.ext4 /dev/nvme1n1'
    not_if 'blkid /dev/nvme1n1'
    action :run
  end

  # Mount the nvme1n1 volume to the specified mount point
  mount node['postgresql']['mount_data_path'] do
    device '/dev/nvme1n1'
    fstype 'ext4'
    options 'defaults'
    action [:mount, :enable]
  end

  # Ensure proper ownership of the mounted directory after mounting
  execute 'fix_mount_ownership' do
    command "chown -R #{node['postgresql']['user']}:#{node['postgresql']['group']} #{node['postgresql']['mount_data_path']}"
    action :run
    only_if "mountpoint -q #{node['postgresql']['mount_data_path']}"
  end

  # Set proper permissions for directory
  directory node['postgresql']['mount_data_path'] do
    owner node['postgresql']['user']
    group node['postgresql']['group']
    mode '0700'
    action :create
    only_if "mountpoint -q #{node['postgresql']['mount_data_path']}"
  end

  execute 'Remove temp directories' do
    command "rm -rf #{node['postgresql']['mount_data_path']}/lost+found"
  end
end
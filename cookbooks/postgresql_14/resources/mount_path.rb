provides :mount_path
unified_mode true

property :mount_point, String, name_property: true
property :device, String, required: true
property :owner, String, default: 'root'
property :group, String, default: 'root'
property :fstype, String, default: 'ext4'
property :mount_options, String, default: 'defaults'
property :success_attribute, [true, false], default: false

action :mount do
  # Check if device exists
  if new_resource.success_attribute
    node.normal['mount_path'][new_resource.mount_point]['mounted'] = false
  end
  raise "Device #{new_resource.device} does not exist! Cannot mount #{new_resource.mount_point}" unless ::File.exist?(new_resource.device)

  # Create mount point directory
  directory new_resource.mount_point do
    owner new_resource.owner
    group new_resource.group
    mode '0755'
    recursive true
    action :create
  end

  # Format the device if not already formatted
  execute "format_#{new_resource.device.gsub('/', '_')}" do
    command "mkfs.#{new_resource.fstype} #{new_resource.device}"
    not_if "blkid #{new_resource.device}"
    action :run
  end

  # Mount the volume to the specified mount point
  mount new_resource.mount_point do
    device new_resource.device
    fstype new_resource.fstype
    options new_resource.mount_options
    action [:mount, :enable]
  end

  # Ensure proper ownership of the mounted directory after mounting
  execute "fix_ownership_#{new_resource.mount_point.gsub('/', '_')}" do
    command "chown -R #{new_resource.owner}:#{new_resource.group} #{new_resource.mount_point}"
    action :run
    only_if "mountpoint -q #{new_resource.mount_point}"
  end

  # Set proper permissions for directory
  directory new_resource.mount_point do
    owner new_resource.owner
    group new_resource.group
    mode '0700'
    action :create
    only_if "mountpoint -q #{new_resource.mount_point}"
  end

  # Remove lost+found directory
  execute "remove_lost_found_#{new_resource.mount_point.gsub('/', '_')}" do
    command "rm -rf #{new_resource.mount_point}/lost+found"
    only_if { ::File.exist?("#{new_resource.mount_point}/lost+found") }
  end

  if new_resource.success_attribute
    node.normal['mount_path'][new_resource.mount_point]['mounted'] = true
  end
end

action :delete do
  # Unmount the volume
  mount new_resource.mount_point do
    device new_resource.device
    action [:umount, :disable]
  end

  # Remove mount point directory
  directory new_resource.mount_point do
    action :delete
    recursive true
  end
end
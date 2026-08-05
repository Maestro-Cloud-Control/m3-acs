provides :mount_path
unified_mode true

require 'shellwords'

property :mount_point, String, name_property: true
property :device, String, required: true
property :owner, String, default: 'root'
property :group, String, default: 'root'
property :fstype, String, default: 'ext4'
property :mount_options, String, default: 'defaults'
property :success_attribute, [true, false], default: false
property :force_format, [true, false], default: false

action :mount do
  # Check if device exists
  if new_resource.success_attribute
    node.normal['mount_path'][new_resource.mount_point]['mounted'] = false
  end
  return unless ::File.exist?(new_resource.device)
  raise "Device #{new_resource.device} is not a block device! Cannot mount #{new_resource.mount_point}" unless ::File.blockdev?(new_resource.device)

  device_formatted = shell_out("blkid #{::Shellwords.escape(new_resource.device)}").exitstatus.zero?

  # Create mount point directory
  directory new_resource.mount_point do
    owner new_resource.owner
    group new_resource.group
    mode '0755'
    recursive true
    action :create
  end

  # Never auto-format an unformatted device unless explicitly requested.
  # This avoids data loss if a different block device appears at the same path after reboot.
  if device_formatted
    Chef::Log.info("Device #{new_resource.device} already has a filesystem. Skipping format for #{new_resource.mount_point}.")
  elsif new_resource.force_format
    execute "format_#{new_resource.device.gsub('/', '_')}" do
      command "mkfs.#{new_resource.fstype} #{new_resource.device}"
      action :run
    end
  else
    Chef::Log.warn("Device #{new_resource.device} appears unformatted. Skipping format and mount for #{new_resource.mount_point} because force_format is false.")
    return
  end

  # Mount the volume to the specified mount point
  mount new_resource.mount_point do
    device new_resource.device
    fstype new_resource.fstype
    options new_resource.mount_options
    action [:mount, :enable]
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

user node['rabbitmq_cluster']['user'] do
  system true
  home node['rabbitmq_cluster']['home_dir']
end

group node['rabbitmq_cluster']['group'] do
  members node['rabbitmq_cluster']['user']
  action :create
end

if node['metadata']['rabbitmq_cluster']['add_data_volume'] == 'true'
  mount_path node['rabbitmq_cluster']['data_dir'] do
    device node['rabbitmq_cluster']['add_data_volume_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['rabbitmq_cluster']['user']
    group node['rabbitmq_cluster']['group']
    action :mount
  end
else
  directory node['rabbitmq_cluster']['data_dir'] do
    owner node['rabbitmq_cluster']['user']
    group node['rabbitmq_cluster']['group']
    mode '0700'
    action :create
    recursive true
  end
end

case node['platform_family']
when 'debian', 'ubuntu'
  cookbook_file "/tmp/install_rabbitmq.sh" do
    source 'setup_rabbitmq_debian.sh'
    owner 'root'
    group 'root'
    mode '0755'
    action :create
  end

when 'rhel', 'fedora'
  cookbook_file "/tmp/install_rabbitmq.sh" do
    source 'setup_rabbitmq_rhel.sh'
    owner 'root'
    group 'root'
    mode '0755'
    action :create
  end
end

execute 'install_rabbitmq' do
  command 'bash /tmp/install_rabbitmq.sh'
  action :run
  not_if { ::File.exist?('/usr/sbin/rabbitmq-server') }
end
package 'unzip'

remote_file "#{Chef::Config['file_cache_path']}/vault.zip" do
  source node['vault_cluster']['url']
  mode '0644'
  action :create
end

execute 'extract_vault' do
  command "unzip -o #{Chef::Config['file_cache_path']}/vault.zip -d /usr/local/bin"
  creates '/usr/local/bin/vault'
  action :run
end

user node['vault_cluster']['user'] do
  comment node['vault_cluster']['usercomm']
  system true
  manage_home false
end

group node['vault_cluster']['group'] do
  members node['vault_cluster']['user']
  action :create
end

if node['metadata']['vault_cluster']['add_data_volume'] == 'true'
  mount_path node['vault_cluster']['mount_data_path'] do
    device node['vault_cluster']['add_data_volume_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    action :mount
  end
else
  directory node['vault_cluster']['data_dir'] do
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    mode '0700'
    action :create
    recursive true
  end
end

[
  node['vault_cluster']['data_dir'],
  node['vault_cluster']['config_dir'],
  node['vault_cluster']['certs_dir'],
  node['vault_cluster']['log_dir']
].each do |dir|
  directory dir do
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    mode '0750'
    action :create
    recursive true
  end
end
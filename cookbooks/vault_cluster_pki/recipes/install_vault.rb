package 'unzip'

remote_file "#{Chef::Config['file_cache_path']}/vault.zip" do
  source node['vault_cluster_pki']['url']
  mode '0644'
  action :create
end

execute 'extract_vault' do
  command "unzip -o #{Chef::Config['file_cache_path']}/vault.zip -d /usr/local/bin"
  creates '/usr/local/bin/vault'
  action :run
end

user node['vault_cluster_pki']['user'] do
  comment node['vault_cluster_pki']['usercomm']
  system true
  manage_home false
end

group node['vault_cluster_pki']['group'] do
  members node['vault_cluster_pki']['user']
  action :create
end

if node['metadata']['vault_cluster_pki']['add_data_volume'] == 'true'
  mount_path node['vault_cluster_pki']['data_dir'] do
    device node['vault_cluster_pki']['add_data_volume_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['vault_cluster_pki']['user']
    group node['vault_cluster_pki']['group']
    action :mount
  end
else
  directory node['vault_cluster_pki']['data_dir'] do
    owner node['vault_cluster_pki']['user']
    group node['vault_cluster_pki']['group']
    mode '0700'
    action :create
    recursive true
  end
end

[
  node['vault_cluster_pki']['data_dir'],
  node['vault_cluster_pki']['config_dir'],
  node['vault_cluster_pki']['certs_dir'],
  node['vault_cluster_pki']['log_dir']
].each do |dir|
  directory dir do
    owner node['vault_cluster_pki']['user']
    group node['vault_cluster_pki']['group']
    mode '0750'
    action :create
    recursive true
  end
end
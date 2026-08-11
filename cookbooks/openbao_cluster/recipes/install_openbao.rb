remote_file "#{Chef::Config['file_cache_path']}/openbao.tar.gz" do
  source node['openbao_cluster']['url']
  mode '0644'
  action :create
end

execute 'extract_openbao' do
  command <<-EOH
    set -e
    workdir="#{Chef::Config['file_cache_path']}/openbao-extract"
    rm -rf "$workdir"
    mkdir -p "$workdir"
    tar -xzf "#{Chef::Config['file_cache_path']}/openbao.tar.gz" -C "$workdir"
    test -f "$workdir/bao"
    install -m 0755 "$workdir/bao" /usr/local/bin/bao
  EOH
  not_if "test -x /usr/local/bin/bao && /usr/local/bin/bao version 2>/dev/null | grep -q '#{node['openbao_cluster']['version']}'"
  action :run
end

user node['openbao_cluster']['user'] do
  comment node['openbao_cluster']['usercomm']
  system true
  manage_home false
end

group node['openbao_cluster']['group'] do
  members node['openbao_cluster']['user']
  action :create
end

if node['metadata']['openbao_cluster']['add_data_volume'] == 'true'
  mount_path node['openbao_cluster']['data_dir'] do
    device node['openbao_cluster']['add_data_volume_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['openbao_cluster']['user']
    group node['openbao_cluster']['group']
    action :mount
  end
else
  directory node['openbao_cluster']['data_dir'] do
    owner node['openbao_cluster']['user']
    group node['openbao_cluster']['group']
    mode '0700'
    action :create
    recursive true
  end
end

[
  node['openbao_cluster']['data_dir'],
  node['openbao_cluster']['config_dir'],
  node['openbao_cluster']['certs_dir'],
  node['openbao_cluster']['log_dir']
].each do |dir|
  directory dir do
    owner node['openbao_cluster']['user']
    group node['openbao_cluster']['group']
    mode '0750'
    action :create
    recursive true
  end
end
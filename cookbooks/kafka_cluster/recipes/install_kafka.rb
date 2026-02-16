#
# Cookbook:: kafka-cluster
# Recipe:: install_kafka
#
# Copyright:: 2024, The Authors, All Rights Reserved.

user node['kafka']['user'] do
    comment node['kafka']['usercomm']
    shell '/sbin/nologin'
end

group node['kafka']['group'] do
    action :create
    members node['kafka']['user']
    append true
end

if node['metadata']['kafka_node']['add_data_volume'] == 'true'
  mount_path node['kafka']['dir'] do
    device node['kafka']['data_device']
    fstype 'ext4'
    owner node['kafka']['user']
    group node['kafka']['group']
    mount_options 'defaults'
    action :mount
  end
else
  directory node['kafka']['dir'] do
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0755'
    action :create
    recursive true
  end
end

directory node['kafka']['logdir'] do
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0755'
  action :create
  recursive true
end

packet_link = node['kafka']['source']
http_code = `curl --max-time 5 -s -o /dev/null -w "%{http_code}" #{packet_link}.md5`
node.default['http_code'] = http_code

log "Source URL returned code: #{http_code}" do
  level :info
end

log 'Standard installation...' do
  level :info
  only_if { http_code.include?('200') }
end
remote_file '/tmp/kafka.tgz' do
  source node['kafka']['source']
  mode '0644'
  action :create
  # only_if { http_code.include?('200') }
end

# log 'Storage installation...' do
#   level :info
#   not_if { http_code.include?('200') }
# end
# remote_file '/tmp/kafka.tgz' do
#   source node['metadata']['common']['storage_url'] + node['kafka']['bin_path']
#   mode '0644'
#   action :create
#   not_if { http_code.include?('200') }
# end

bash 'unpack_kafka' do
  cwd '/tmp'
  code <<-EOH
    tar -xvzf kafka.tgz -C #{node['kafka']['dir']} --strip 1
    chown -R #{node['kafka']['user']}:#{node['kafka']['group']} #{node['kafka']['dir']}
  EOH
  not_if { ::File.exist?("#{node['kafka']['dir']}/kafka_cluster_id.txt") }    
end

template "#{node['kafka']['dir']}/bin/kafka-server-start.sh" do
  source 'kafka-server-start.sh.erb'
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0755'
  only_if { node['metadata']['kafka_node']['enable_monitoring'] == 'true' }
end

directory "#{node['kafka']['dir']}/ssl" do
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0700'
  action :create
  recursive true
end

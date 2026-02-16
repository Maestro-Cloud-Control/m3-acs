# Update all available packages

apt_update 'update_all' do
  ignore_failure true
  action :update
end

# Install Java

package 'openjdk-11-jdk' do
  action :install
end

http_code = `curl -s -o /dev/null -w "%{http_code}" https://aws.amazon.com/corretto/`
node.default['http_code'] = http_code

log "Source URL returned code: #{http_code}" do
  level :info
end

log 'Standard installation...' do
  level :info
  only_if { http_code.include?('200') }
end

remote_file '/opt/flink.tgz' do
  source "#{node['flink']['source']}"
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  only_if { http_code.include?('200') }
end

log 'Storage installation...' do
  level :info
  not_if { http_code.include?('200') }
end

remote_file '/opt/flink.tgz' do
  source node['metadata']['common']['storage_url'] + node['bin_path']
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  not_if { http_code.include?('200') }
end


# Unzip archive

extract_command = %(
  tar xzvf /opt/flink.tgz;
  ln -s /opt/flink-#{node['flink']['version']}/bin/flink /usr/local/bin/flink
)

execute 'extract_tar' do
  command extract_command
  cwd '/opt'
  action :run
  only_if { ::File.exist?('/opt/flink.tgz') }
  not_if  { ::File.exist?('/usr/local/bin/flink') }
end

# Configure Rest&Web service to listen connections on node's public ip

ruby_block 'replace localhost to node ip' do
  block do
    fe = Chef::Util::FileEdit.new("/opt/flink-#{node['flink']['version']}/conf/flink-conf.yaml")
    fe.search_file_replace('rest.bind-address: localhost', 'rest.bind-address: 0.0.0.0')
    fe.write_file
  end
end

# Start flink cluster

execute 'start_flink_cluster' do
  command "bash /opt/flink-#{node['flink']['version']}/bin/start-cluster.sh"
end

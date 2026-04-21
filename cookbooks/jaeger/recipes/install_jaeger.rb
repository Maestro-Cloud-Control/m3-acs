#
# Cookbook:: jaeger
# Recipe:: install_jaeger
#
# Copyright:: 2025, The Authors, All Rights Reserved.

source_url = node['jaeger']['source_url']
http_code = `curl -s -o /dev/null -w "%{http_code}" #{source_url}`
node.default['http_code'] = http_code

log "Source URL returned code: #{http_code}" do
  level :info
end

log 'Standard installation...' do
  level :info
  only_if { http_code.include?('200') }
end

# Download Jaeger from GitHub releases
remote_file "#{Chef::Config['file_cache_path']}/#{node['jaeger']['archive_name']}" do
  source source_url
  mode '0644'
  action :create
  # only_if { http_code.include?('200') }
end

# log 'Storage installation...' do
#   level :info
#   not_if { http_code.include?('200') }
# end

# # Download from storage if GitHub is not available
# remote_file "#{Chef::Config['file_cache_path']}/#{node['jaeger']['archive_name']}" do
#   source node['metadata']['common']['storage_url'] + node['jaeger']['bin_path']
#   mode '0644'
#   action :create
#   not_if { http_code.include?('200') }
# end

# Extract Jaeger archive
execute 'extract_jaeger' do
  command "tar -xzf #{Chef::Config['file_cache_path']}/#{node['jaeger']['archive_name']} -C #{node['jaeger']['install_dir']} --strip-components=1"
  creates "#{node['jaeger']['install_dir']}/jaeger"
  action :run
end

# Create symlinks for easier access (only jaeger binary)
link "/usr/local/bin/jaeger" do
  to "#{node['jaeger']['install_dir']}/jaeger"
  action :create
  only_if { ::File.exist?("#{node['jaeger']['install_dir']}/jaeger") }
end

# Set ownership
execute 'set_jaeger_ownership' do
  command "chown -R #{node['jaeger']['user']}:#{node['jaeger']['group']} #{node['jaeger']['install_dir']}"
  action :run
end

directory node['jaeger']['certs_dir'] do
  owner node['jaeger']['user']
  group node['jaeger']['group']
  mode '0700'
  action :create
end

file "#{node['jaeger']['certs_dir']}/jaeger.crt" do
  content lazy { ::File.read(node['jaeger']['ssl']['cert_file']) }
  owner node['jaeger']['user']
  group node['jaeger']['group']
  mode '0644'
  action :create
end

file "#{node['jaeger']['certs_dir']}/jaeger.key" do
  content lazy { ::File.read(node['jaeger']['ssl']['key_file']) }
  owner node['jaeger']['user']
  group node['jaeger']['group']
  mode '0600'
  action :create
end

file "#{node['jaeger']['certs_dir']}/ca.crt" do
  content lazy { ::File.read(node['jaeger']['ssl']['ca_file']) }
  owner node['jaeger']['user']
  group node['jaeger']['group']
  mode '0644'
  action :create
  only_if { ::File.exist?(node['jaeger']['ssl']['ca_file']) }
end
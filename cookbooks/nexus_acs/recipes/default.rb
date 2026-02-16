#
# Cookbook:: nexus_acs
# Recipe:: default
#
# Copyright:: 2024, All Rights Reserved.

include_recipe 'nexus_acs::ssl'

package "openjdk-#{node['java']['jdk_version']}-jdk" do
  action :install
end

group node['nexus']['group'] do
  system true
end

user node['nexus']['user'] do
  gid node['nexus']['group']
  shell '/bin/bash'
  home node['nexus']['home']
  system true
end

user_ulimit 'nexus' do
  filehandle_limit 65536
  filename 'nexus.conf'
end

file '/etc/security/limits.d/nexus.conf' do
  content 'nexus - nofile 65536'
  mode '0644'
  owner 'root'
  group 'root'
end

remote_file "#{Chef::Config[:file_cache_path]}/nexus.tar.gz" do
  source node['nexus']['download_url']
  mode '0644'
  action :create
end

bash 'unpack nexus archive' do
  code <<-EOH
    tar -xzvf #{Chef::Config[:file_cache_path]}/nexus.tar.gz -C #{Chef::Config[:file_cache_path]}
    mv #{Chef::Config[:file_cache_path]}/nexus-3.* #{node['nexus']['home']}
    mv #{Chef::Config[:file_cache_path]}/sonatype-work #{node['nexus']['sonatype']['home']}
    chown -R #{node['nexus']['user']}:#{node['nexus']['user']} #{node['nexus']['home']} #{node['nexus']['sonatype']['home']}
  EOH
end

# TO DO: get nexus.tar from storage 
# archive_file 'extract_nexus_package' do
#   path "#{Chef::Config[:file_cache_path]}/nexus.tar"
#   destination '/opt'
#   owner 'root'
#   group 'root'
#   action :extract
# end

# # Uncomment and set the value of the 'run_as_user' option
# ruby_block 'edit_nexus_rc_file' do
#   block do
#     file = Chef::Util::FileEdit.new("#{node['nexus']['home']}/bin/nexus.rc")
#     file.search_file_replace_line(/^#?run_as_user=.*/, 'run_as_user="nexus"')
#     file.write_file
#   end
#   only_if { ::File.exist?("#{node['nexus']['home']}/bin/nexus.rc") }
# end

file "#{node['nexus']['home']}/bin/nexus.rc" do
  content 'run_as_user="nexus"'
  mode '0644'
  owner 'nexus'
  group 'nexus'
end

systemd_unit 'nexus.service' do
  content({ Unit: {
            Description: 'Nexus service',
            After: 'network.target',
          },
          Service: {
            Type: 'forking',
            User: node['nexus']['user'],
            WorkingDirectory: node['nexus']['home'],
            Environment: [
              
            ],
            ExecStart: "#{node['nexus']['home']}/bin/nexus start",
            ExecStop: "#{node['nexus']['home']}/bin/nexus stop",

            Restart: 'always',
          },
          Install: {
            WantedBy: 'multi-user.target',
          } })
  action [:create, :enable, :start]
end

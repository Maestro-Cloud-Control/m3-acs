remote_file "#{Chef::Config['file_cache_path']}/add_bareos_repository.sh" do
  source node['bareos']['repo_script']
  mode '0755'
  action :create
end

execute 'Add bareos repository' do
  command "#{Chef::Config['file_cache_path']}/add_bareos_repository.sh"
  not_if { ::File.exist?('/etc/apt/sources.list.d/bareos.sources') || ::File.exist?('/etc/yum.repos.d/bareos.repo') }
end

execute 'Update package index' do
  case node['platform_family']
  when 'rhel', 'fedora'
    command 'dnf makecache'
  when 'debian', 'ubuntu'
    command 'apt-get update'
  end
  action :run
end

packages = [
  'bareos',
  'bareos-webui',
  'bareos-database-postgresql',
  'nginx'
]

package packages do
  action :install
end

node.normal['backup']['server_name'] = node['metadata']['bareos_server']['backup_server_name']
node.save

# Store backup server name in file for reference
file '/etc/bareos/server_name' do
  content node['metadata']['bareos_server']['backup_server_name']
  owner 'root'
  group 'root'
  mode '0644'
  action :create
end
Chef::Log.info('Backup server installation completed.')
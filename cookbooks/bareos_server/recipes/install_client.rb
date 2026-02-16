#
# Cookbook:: bareos_server
# Recipe:: install_client
#
# Installs and configures Bareos client (file daemon) with auto-registration
#

# Get server name from metadata or use a default
bareos_server_name = node['backup']['server_name']
client_role = node['backup']['role']

if bareos_server_name.nil? || bareos_server_name.empty?
  Chef::Log.warn('No Bareos server name specified in metadata. Skipping client installation.')
  return
end

# Install Bareos repository
remote_file "#{Chef::Config['file_cache_path']}/add_bareos_repositories.sh" do
  source node['bareos']['repo_script']
  mode '0755'
  action :create
end

execute 'fix gpg: cannot open /dev/tty' do
  command "sed -i 's/gpg --dearmor -o/gpg --batch --yes --dearmor -o/g' #{Chef::Config['file_cache_path']}/add_bareos_repositories.sh"
  action :run
  only_if { node['platform_family'] == 'debian' }
end

execute 'add_bareos_repositories' do
  command "bash #{Chef::Config['file_cache_path']}/add_bareos_repositories.sh"
  action :run
  not_if { ::File.exist?('/etc/apt/sources.list.d/bareos.sources') || ::File.exist?('/etc/yum.repos.d/bareos.repo') }
end

# Update package index
execute 'Update package index for Bareos' do
  case node['platform_family']
  when 'rhel', 'fedora'
    command 'dnf makecache -y'
  when 'debian', 'ubuntu'
    command 'apt-get update -y'
  end
  action :run
end

# Install Bareos file daemon
case node['platform_family']
when 'debian', 'ubuntu'
  package 'bareos-filedaemon' do
    action :install
  end
when 'rhel', 'fedora'
  package 'bareos-filedaemon' do
    action :install
  end
end

# Allow firewall ports for Bareos file daemon
case node['platform_family']
when 'debian', 'ubuntu'
  # Configure ufw if enabled
  execute 'allow bareos-fd port in ufw' do
    command 'ufw allow 9102/tcp'
    action :run
    only_if 'which ufw && ufw status | grep -q "Status: active"'
  end
when 'rhel', 'fedora'
  # Configure firewall-cmd if enabled
  execute 'allow bareos-fd port in firewalld' do
    command 'firewall-cmd --permanent --add-port=9102/tcp && firewall-cmd --reload'
    action :run
    only_if 'which firewall-cmd && systemctl is-active firewalld'
  end
end

# Generate a password for this client
client_password = node['backup']['password'] rescue nil
if client_password.nil?
  require 'securerandom'
  client_password = SecureRandom.alphanumeric(16)
end

# Set backup attributes
node.normal['backup']['client'] = 'true'
node.normal['backup']['password'] = client_password
node.save

Chef::Log.info("Configured as backup client for server: #{bareos_server_name}, role: #{client_role}")

# Configure Bareos file daemon director
template '/etc/bareos/bareos-fd.d/director/bareos-dir.conf' do
  source 'bareos-dir.conf.erb'
  owner 'bareos'
  group 'bareos'
  mode '0600'
  sensitive true
  action :create
  variables(
    password: client_password
  )
  notifies :restart, 'service[bareos-fd]'
end

# Enable and start Bareos file daemon
service 'bareos-fd' do
  action [:enable, :start]
end

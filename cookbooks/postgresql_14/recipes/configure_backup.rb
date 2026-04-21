#
# Cookbook:: postgresql_14
# Recipe:: configure_backup
#
# Deploys the PostgreSQL backup/restore utility script used by Bareos.
# Script connects via Unix socket (peer auth) as the postgres OS user.
# Must be executed with sudo privileges.

cookbook_file '/usr/bin/pgsql_backup_restore' do
  source 'pgsql_backup_restore.sh'
  owner 'root'
  group 'root'
  mode '0700'
  action :create
end

node.normal['backup']['server_name'] = node['metadata']['postgresql']['backup_server']
node.normal['backup']['role'] = 'postgresql'
if node['metadata']['postgresql']['hostname'] && node['metadata']['postgresql']['domain']
    node.normal['backup']['fqdn'] = "#{node['metadata']['postgresql']['hostname']}.#{node['metadata']['postgresql']['domain']}"
  else
    node.normal['backup']['fqdn'] = node['ipaddress']
  end
include_recipe 'bareos_server::install_client'

eporch2_meta_data 'meta_data' do
  name 'powerdns'
  action :nothing
end.run_action(:update)

include_recipe 'powerdns::install_postgresql'
include_recipe 'powerdns::install_pdns'
include_recipe 'powerdns::configure_pdns'

Chef::Log.info('PowerDNS installation and configuration completed.')

if node['metadata']['powerdns']['enable_backup'] == 'true'
  node.normal['backup']['server_name'] = node['metadata']['powerdns']['backup_server']
  node.normal['backup']['role'] = 'powerdns'
  if node['metadata']['powerdns']['hostname'] && node['metadata']['powerdns']['domain']
    node.normal['backup']['fqdn'] = "#{node['metadata']['powerdns']['hostname']}.#{node['metadata']['powerdns']['domain']}"
  else
    node.normal['backup']['fqdn'] = node['ipaddress']
  end
  include_recipe 'bareos_server::install_client'
end

if node['metadata']['powerdns']['enable_monitoring'] == 'true'
  include_recipe 'powerdns::configure_monitoring'
end
eporch2_meta_data 'meta_data' do
  name 'openbao'
  action :nothing
end.run_action(:update)

include_recipe 'openbao::install_openbao'
include_recipe 'openbao::configure_openbao'

if node['metadata']['openbao']['enable_backup'] == 'true'
  node.normal['backup']['server_name'] = node['metadata']['openbao']['backup_server']
  node.normal['backup']['role'] = 'openbao'
  if node['metadata']['openbao']['hostname'] && node['metadata']['openbao']['domain']
    node.normal['backup']['fqdn'] = "#{node['metadata']['openbao']['hostname']}.#{node['metadata']['openbao']['domain']}"
  else
    node.normal['backup']['fqdn'] = node['ipaddress']
  end
  include_recipe 'bareos_server::install_client'
  include_recipe 'openbao::configure_backup'
end

if node['metadata']['openbao']['enable_monitoring'] == 'true'
  include_recipe 'openbao::configure_monitoring'
end
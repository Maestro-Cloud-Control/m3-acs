eporch2_meta_data 'meta_data' do
  name 'mongodb'
  action :nothing
end.run_action(:update)

include_recipe 'mongodb::install_mongo'
include_recipe 'mongodb::configure_mongo'

if node['metadata']['mongodb']['enable_backup'] == 'true'
  node.normal['backup']['server_name'] = node['metadata']['mongodb']['backup_server']
  node.normal['backup']['role'] = 'mongodb'
  if node['metadata']['mongodb']['hostname'] && node['metadata']['mongodb']['domain']
    node.normal['backup']['fqdn'] = "#{node['metadata']['mongodb']['hostname']}.#{node['metadata']['mongodb']['domain']}"
  else
    node.normal['backup']['fqdn'] = node['ipaddress']
  end
  include_recipe 'bareos_server::install_client'
  include_recipe 'mongodb::configure_backup'
end

if node['metadata']['mongodb']['enable_monitoring'] == 'true'
  include_recipe 'mongodb::configure_monitoring'
end

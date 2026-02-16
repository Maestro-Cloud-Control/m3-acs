eporch2_meta_data 'meta_data' do
  name 'bareos_server'
  action :nothing
end.run_action(:update)

include_recipe 'bareos_server::install_postgresql'
include_recipe 'bareos_server::install_server'
include_recipe 'bareos_server::configure_bareos'
include_recipe 'bareos_server::update_jobdefs'

# Register clients only after server is fully configured
ruby_block 'Wait for Bareos Director to be ready' do
  block do
    sleep 5
  end
  action :run
  only_if { node['bareos']['server_configured'] == 'true' }
end

include_recipe 'bareos_server::register_clients'


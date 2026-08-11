eporch2_meta_data 'meta_data' do
  name 'kiali'
  action :nothing
end.run_action(:update)

include_recipe 'kiali::install_kiali'
include_recipe 'kiali::configure_kiali'

if node['metadata']['kiali']['configure_ssl'] == 'true'
  include_recipe 'kiali::ssl'
end
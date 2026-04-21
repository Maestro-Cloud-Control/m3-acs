eporch2_meta_data 'meta_data' do
  name 'kiali'
  action :nothing
end.run_action(:update)

include_recipe 'kiali::install_kiali'


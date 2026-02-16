eporch2_meta_data 'grafana_acs' do
    action :nothing
end.run_action(:update)

node.save

include_recipe 'grafana_acs::grafana'
if node['metadata']['grafana_acs']['configure_ssl'] == 'true'
  include_recipe 'grafana_acs::ssl'
end
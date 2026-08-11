eporch2_meta_data 'prometheus' do
    action :nothing
end.run_action(:update)

case node['platform_family']
when 'debian'
  apt_update 'update' do
    action :update
  end
when 'rhel'
  execute 'yum update' do
    command 'yum -y update'
    action :run
  end
end


include_recipe 'prometheus_acs::prometheus'
if node['metadata']['prometheus']['configure_ssl'] == 'true'
  include_recipe 'prometheus_acs::ssl'
end

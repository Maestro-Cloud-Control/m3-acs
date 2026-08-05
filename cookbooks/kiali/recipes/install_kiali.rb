remote_file '/usr/local/bin/kiali' do
  source node['kiali']['url']
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  not_if { ::File.exist?('/usr/local/bin/kiali') }
end

user node['kiali']['user'] do
  comment 'Kiali Service User'
  home node['kiali']['user_dir']
  shell '/bin/bash'
  manage_home true
  action :create
end

directory node['kiali']['config_dir'] do
  owner node['kiali']['user']
  group node['kiali']['group']  
  mode '0700'
  action :create
end

directory "#{node['kiali']['user_dir']}/.kube/" do
  owner node['kiali']['user']
  group node['kiali']['group']    
  mode '0700'
  action :create
  recursive true
end
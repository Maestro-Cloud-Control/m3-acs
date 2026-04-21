remote_file '/usr/local/bin/kiali' do
  source "https://github.com/kiali/kiali/releases/download/v#{node['kiali']['version']}/kiali-linux-amd64"
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  not_if { ::File.exist?('/usr/local/bin/kiali') }
end

file '/etc/cinc/.kiali_installed' do
  content "Kiali installed at #{Time.now}\n"
  owner 'root'
  group 'root'
  mode '0644'
  action :create
  not_if { ::File.exist?('/etc/cinc/.kiali_installed') }
end

user node['kiali']['kiali_user'] do
  comment 'Kiali Service User'
  home node['kiali']['user_home']
  shell '/bin/bash'
  manage_home true
  action :create
end

directory "#{node['kiali']['user_home']}/.kube/" do
  owner node['kiali']['kiali_user']
  group node['kiali']['kiali_user']  
  mode '0700'
  action :create
  recursive true
end

template "#{node['kiali']['user_home']}/.kube/config" do
  source 'kubeconfig.erb'
  owner node['kiali']['kiali_user']
  group node['kiali']['kiali_user']
  mode '0600'
  variables(
    cluster_name: node['metadata']['kiali']['cluster_name'],
    token: node['metadata']['kiali']['token'],
    server_address: node['metadata']['kiali']['server_address'],
    tls_enabled: node['metadata']['kiali']['tls_enabled'].to_s == "true",
    ca_cert: node['kiali']['ca_cert']
  ) 
  action :create
end

template '/tmp/kiali-cr.yaml' do
  source 'kiali.yaml.erb'
  owner node['kiali']['kiali_user']
  group node['kiali']['kiali_user']
  mode '0644'
  variables(
    password: node['metadata']['kiali']['admin_password'],
    prometheus_url: node['metadata']['kiali']['domain'],
    username: node['kiali']['prometheus_admin_username'],
    prometheus_url: "prometheus.adam.az.syndicate.team", 
    prometheus_admin_password: node['metadata']['kiali']['prometheus_admin_password']
  ) 
  action :create
end

template '/etc/systemd/system/kiali.service' do
  source 'kiali.service.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    user: node['kiali']['kiali_user'],
    kubeconfig: "#{node['kiali']['user_home']}/.kube/config",
    config: '/tmp/kiali-cr.yaml'
  )
  notifies :run, 'execute[systemctl-daemon-reload]', :immediately
end

execute 'systemctl-daemon-reload' do
  command 'systemctl daemon-reload'
  action :nothing
end

service 'kiali' do
  action [:enable, :start]
end
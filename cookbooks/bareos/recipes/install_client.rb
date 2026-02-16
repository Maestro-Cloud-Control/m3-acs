eporch2_meta_data 'meta_data' do
  name 'bareos_client'
  action :nothing
end.run_action(:update)

remote_file '/tmp/add_bareos_repositories.sh' do
  source node['bareos']['reposcript']
  mode '0755'
  action :create
end

execute 'fix gpg: cannot open /dev/tty' do
  command "sed -i 's/gpg --dearmor -o/gpg --batch --yes --dearmor -o/g' /tmp/add_bareos_repositories.sh "
  action :run
end

execute 'add_bareos_repositories' do
  command 'bash /tmp/add_bareos_repositories.sh'
  action :run
end

chef_sleep 'Waiting for service' do
  seconds 15
end

case node['platform']
when 'ubuntu'
  apt_update 'update_all' do
    action :update
  end

  package 'bareos-filedaemon' do
    action :install
  end

when 'centos'
  execute 'install bareos fd' do
    command 'dnf install bareos-fd -y'
    action :run
  end
end

service 'bareos-fd' do
  action [:enable, :start]
end

file '/tmp/password' do
  content node['metadata']['bareos_client']['password']
  mode '600'
end

template "/etc/bareos/bareos-fd.d/director/bareos-dir.conf" do
  source 'bareos-dir.conf.erb'
  owner  'bareos'
  group  'bareos'
  mode   '0600'
  sensitive true
  action :create
  variables(
    :password => node['metadata']['bareos_client']['password']
  )
  notifies :restart, 'service[bareos-fd]'
end

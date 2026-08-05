remote_directory '/etc/bareos/bareos-dir.d/jobdefs' do
  source 'jobdefs'
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  notifies :run, 'execute[bconsole reload]', :immediately
end

# Copy pools configuration
directory '/etc/bareos/bareos-dir.d/pool' do
  owner 'root'
  group 'root'
  mode '0755'
  action :create
end

cookbook_file '/etc/bareos/bareos-dir.d/pool/pools.conf' do
  source 'pools.conf'
  owner 'root'
  group 'root'
  mode '0644'
  notifies :run, 'execute[bconsole reload]', :immediately
end

directory '/etc/bareos/bareos-dir.d/schedule' do
  owner 'root'
  group 'root'
  mode '0755'
  action :create
end

cookbook_file '/etc/bareos/bareos-dir.d/schedule/schedules.conf' do
  source 'schedules.conf'
  owner 'root'
  group 'root'
  mode '0644'
  notifies :run, 'execute[bconsole reload]', :immediately
end

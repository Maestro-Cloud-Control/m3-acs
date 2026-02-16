remote_directory '/etc/bareos/bareos-dir.d/jobdefs' do
  source 'jobdefs'
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  notifies :run, 'execute[bconsole reload]', :immediately
end

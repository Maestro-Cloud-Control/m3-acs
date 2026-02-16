# create user with backup perm
port = node['metadata']['mongodb']['port']
domain = "mongodb.#{node['metadata']['mongodb']['domain']}"
admin_username = node['metadata']['mongodb']['admin_name']
admin_password = node['metadata']['mongodb']['admin_password']
backup_password = node['metadata']['mongodb']['backup_password']

template "/tmp/create_backup_user.js" do
  source 'create_backup.js.erb'
  owner node['mongodb']['user']
  group node['mongodb']['group']
  mode '0600'
  variables(
    user: node['mongodb']['backup_user'],
    pwd: backup_password
  )
  sensitive true
  not_if { ::File.exist?('/etc/cinc/.mongodb_backup_user_created') }
end

execute 'create_backup_user' do
  command "mongosh --host #{domain} --port #{port} --tls --tlsCertificateKeyFile #{node['mongodb']['ssl_dir']}/client.pem --tlsCAFile #{node['mongodb']['ssl_dir']}/CAs/public.crt   --username '#{admin_username}' --password '#{admin_password}' --authenticationDatabase admin  --file /tmp/create_backup_user.js"
  retries 30
  retry_delay 10
  action :run
  only_if { ::File.exist?('/etc/cinc/.mongodb_initialized') }
  not_if { ::File.exist?('/etc/cinc/.mongodb_backup_user_created') }
end

# create script for credentials and connection string

template "/etc/cinc/mongodb_backup_script.sh" do
  source 'backup_script.sh.erb'
  owner node['mongodb']['user']
  group node['mongodb']['group']
  mode '0600'
  variables(
    username: node['mongodb']['backup_user'],
    password: backup_password, 
    host: domain,
    port: port,
    ca_cert_path: "#{node['mongodb']['ssl_dir']}/CAs/public.crt",
    client_cert_path: "#{node['mongodb']['ssl_dir']}/client.pem"
  )
  sensitive true
  not_if { ::File.exist?('/etc/cinc/mongodb_backup_script.sh') }
end

# update job definition for mongo to call script


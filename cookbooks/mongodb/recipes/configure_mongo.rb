port = node['metadata']['mongodb']['port']
domain = "mongodb.#{node['metadata']['mongodb']['domain']}"
configure_ssl = node['metadata']['mongodb']['configure_ssl']
admin_username = node['metadata']['mongodb']['admin_name']
admin_password = node['metadata']['mongodb']['admin_password']


if configure_ssl
  execute 'add mongo host entry' do
    command "echo '#{node['ipaddress']} #{domain}' >> /etc/hosts"
    not_if "grep -q 'mongo.#{domain}' /etc/hosts"
  end

  mongo_certs node['mongodb']['config_dir'] do
    certs_dir node['mongodb']['ssl_dir']
    server_common_name 'Mongo Server Certificate'
    client_common_name 'Mongo Client Certificate'
    owner node['mongodb']['user']
    group node['mongodb']['group']
    ca_common_name 'Mongo Root CA'
    domain domain
    san_dns ['localhost', node['fqdn'], domain]
    sensitive true
    action [:create, :combine]
    not_if { ::File.exist?("#{node['mongodb']['ssl_dir']}/mongodb.pem") && ::File.exist?("#{node['mongodb']['ssl_dir']}/CAs/public.crt") }
  end
end

template "#{node['mongodb']['config_dir']}/mongod.conf" do
  source 'mongo.conf.erb'
  owner node['mongodb']['user']
  group node['mongodb']['group']
  mode '0640'
  variables(
    bind_address: "#{node['mongodb']['bind']}",
    port: port,
    logfile: "#{node['mongodb']['log_dir']}/mongod.log",
    work_dir: node['mongodb']['data_dir'],
    max_connections: node['mongodb']['max_connection'],
    authorization: ::File.exist?('/etc/cinc/.mongodb_initialized') ? 'enabled' : 'disabled',
    tls_mode: configure_ssl ? 'requireTLS' : 'disabled',
    tls_cert_file: configure_ssl ? "#{node['mongodb']['ssl_dir']}/mongodb.pem" : nil,
    tls_CA_file: configure_ssl ? "#{node['mongodb']['ssl_dir']}/CAs/public.crt" : nil 
  )
  sensitive true
  notifies :restart, "service[#{node['mongodb']['service_name']}]", :delayed
end

service node['mongodb']['service_name'] do
  supports status: true, restart: true, reload: true
  action [:enable, :start]
  ignore_failure false
end

# Wait for MongoDB to be ready after initial restart
execute 'wait_for_mongodb_initial' do
  command "mongosh --host #{domain} --port #{port} --tls --tlsCertificateKeyFile #{node['mongodb']['ssl_dir']}/client.pem --tlsCAFile #{node['mongodb']['ssl_dir']}/CAs/public.crt  --eval \"db.adminCommand('ping')\""
  retries 30
  retry_delay 2
  action :run
  not_if { ::File.exist?('/etc/cinc/.mongodb_initialized') }
end

# Create admin user on initial setup
execute 'create_mongo_admin_initial' do
  command "mongosh --host #{domain} --port #{port} --tls --tlsCertificateKeyFile #{node['mongodb']['ssl_dir']}/client.pem --tlsCAFile #{node['mongodb']['ssl_dir']}/CAs/public.crt --eval \"db.getSiblingDB('admin').createUser({user:'#{admin_username}',pwd:'#{admin_password}',roles:[{role:'userAdminAnyDatabase',db:'admin'},{role:'root',db:'admin'}]})\""
  action :run
  not_if { ::File.exist?('/etc/cinc/.mongodb_initialized') }
  notifies :create, "template[#{node['mongodb']['config_dir']}/mongod.conf]", :immediately
end

# Wait for MongoDB to be ready after enabling auth
execute 'wait_for_mongodb' do
  command "mongosh --host #{domain} --port #{port} --tls --tlsCertificateKeyFile #{node['mongodb']['ssl_dir']}/client.pem --tlsCAFile #{node['mongodb']['ssl_dir']}/CAs/public.crt   --username '#{admin_username}' --password '#{admin_password}' --authenticationDatabase admin --eval \"db.adminCommand('ping')\""
  retries 30
  retry_delay 2
  action :run
  not_if { ::File.exist?('/etc/cinc/.mongodb_initialized') }
  notifies :create, 'file[/etc/cinc/.mongodb_initialized]', :immediately
end

# Mark service as initialized
file '/etc/cinc/.mongodb_initialized' do
  content "MongoDB initialized at #{Time.now}\n"
  owner 'root'
  group 'root'
  mode '0644'
  action :nothing
end

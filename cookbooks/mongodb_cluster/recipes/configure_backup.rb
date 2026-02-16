node_id = node['metadata']['mongodb_cluster']['node_id']
backup_password = node['metadata']['mongodb_cluster']['backup_password']
admin_username = node['metadata']['mongodb_cluster']['admin_name']
admin_password = node['metadata']['mongodb_cluster']['admin_password']
port = node['metadata']['mongodb_cluster']['port']

execute "create_backup_user" do
  command lazy { "mongosh #{node['mongodb_cluster']['mongo_uri']} --tls --tlsCertificateKeyFile #{node['mongodb']['ssl_client_file']} --tlsCAFile #{node['mongodb']['ssl_ca_file']}   --username '#{admin_username}' --password '#{admin_password}' --authenticationDatabase admin --eval \"db.getSiblingDB('admin').createUser({user:'#{node['mongodb']['backup_user']}', pwd: '#{backup_password}', roles: [ { role: 'backup', db: 'admin'}, { role: 'restore', db: 'admin'}, ]})\"" }
  only_if { node_id.to_i == 1 && ::File.exist?('/etc/cinc/.mongodb_initialized')}
  not_if { ::File.exist?('/etc/cinc/.mongodb_backup_user_created') }
end

template "/etc/cinc/mongodb_backup_script.sh" do
  source 'backup_script.sh.erb'
  owner 'bareos'
  group 'bareos'
  mode '0700'
  variables lazy {
    {
      username: node['mongodb']['backup_user'],
      password: backup_password, 
      mongo_hosts: node['mongodb_cluster']['hosts'],
      ca_cert_path: node['mongodb']['ssl_ca_file'],
      server_cert_path: node['mongodb']['ssl_server_file'],
      replica_set_name: node['mongodb']['replset']
    }
  } 
  sensitive true
  not_if { ::File.exist?('/etc/cinc/mongodb_backup_script.sh') }
end

file '/etc/cinc/.mongodb_backup_user_created' do
  content "MongoDB backup user created at #{Time.now}\n"
  owner 'root'
  group 'root'
  mode '0644'
  action :create_if_missing
end
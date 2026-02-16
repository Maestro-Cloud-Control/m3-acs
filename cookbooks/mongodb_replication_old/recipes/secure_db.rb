execute 'add_admin' do
  command "mongo admin --eval \"db.getSiblingDB('admin').createUser({user: '#{node['mongodb']['admin']['user']}', pwd: '#{node['mongodb']['admin']['pass']}', roles: ['root']})\""
  action :run
end

ruby_block 'insert_lines' do
  block do
    file = Chef::Util::FileEdit.new('/etc/mongod.conf')
    file.insert_line_after_match('security', "security:\n  authorization: enabled")
    file.write_file
  end
end

file '/var/key' do
  content node['mongodb']['net']['keyfile']
  owner 'mongodb'
  group 'mongodb'
  mode '0400'
  action :create
end

ruby_block 'insert_key_lines' do
  block do
    file = Chef::Util::FileEdit.new('/etc/mongod.conf')
    file.insert_line_after_match('authorization', '  keyFile: /var/key')
    file.write_file
  end
end

service 'mongod' do
  action :restart
end

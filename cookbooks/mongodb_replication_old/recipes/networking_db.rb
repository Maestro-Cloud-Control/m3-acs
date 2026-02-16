ruby_block 'insert_net_lines' do
  block do
    file = Chef::Util::FileEdit.new('/etc/mongod.conf')
    file.search_file_replace_line('bindIp', "  bindIp: #{node['mongodb']['net']['bindIp']}")
    file.search_file_replace_line('port', "  port: #{node['mongodb']['net']['port']}")
    file.write_file
  end
end

ruby_block 'insert_replication_lines' do
  block do
    file = Chef::Util::FileEdit.new('/etc/mongod.conf')
    file.search_file_replace_line('replication', "replication:\n  replSetName: #{node['mongodb']['rs']['name']}")
    file.write_file
  end
end

service 'mongod' do
  action :restart
end

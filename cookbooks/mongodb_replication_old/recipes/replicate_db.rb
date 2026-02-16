matching_node = search(:node, 'roles:mongodb_*',
  filter_result: {
    roles: [ 'roles' ],
    fqdn: [ 'fqdn' ],
  }
)

log 'log1' do
  message <<-EOM

  ================================================
  We got some matched node here:

  #{matching_node}

  ================================================
  EOM
  level :warn
end

member =
{
  '_id' => 0,
  'host' => 'some_fqdn',
  'arbiterOnly' => false,
  'priority' => 1,
}
id = 1
members = []
matching_node.each do |each|
  memberx = member.clone
  memberx['host'] = each['fqdn']
  memberx['priority'] = 5 if each['roles'][1] == 'mongodb_primary'
  memberx['arbiterOnly'] = true if each['roles'][1] == 'mongodb_arbiter'
  if each['roles'][1] == 'mongodb_primary'
    memberx['_id'] = 0
  else
    memberx['_id'] = id
    id += 1
  end
  members.push(memberx)
  log 'logerz' do
    message "\n\n#{memberx}\n==========================="
    level :info
  end
end
node.default['mongodb']['members'] = members

log 'mems' do
  message  <<-EOM

  =============================
  #{node['mongodb']['members']}
  #{node['fqdn']}
  =============================
  EOM
  level :info
end

node.default['mongodb']['full_url'] = "mongodb://#{node['mongodb']['admin']['user']}:#{node['mongodb']['admin']['pass']}@#{node['ec2']['public_hostname']}:#{node['mongodb']['net']['port']}"

service 'mongod' do
  action :restart
end

chef_sleep 'pausefor20s' do
  seconds 20
end

bash 'initiate replicaset' do
  code <<-EOH
mongo -u '#{node['mongodb']['admin']['user']}' -p '#{node['mongodb']['admin']['pass']}' \
--eval 'rs.initiate({_id:"#{node['mongodb']['rs']['name']}",members:#{node['mongodb']['members'].to_json}})'
  EOH
end

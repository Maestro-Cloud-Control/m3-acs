#
# Cookbook Name:: mongodb
# Recipe:: default

apt_update 'update' do
  action :update
end.run_action(:update)

package 'apt-transport-https' do
  action :install
end

eporch2_meta_data 'mongodb' do
  action :nothing
end.run_action(:update)

node.override['mongodb']['config']['mongod']['storage'] ||= {}
node.override['mongodb']['config']['mongod']['storage']['journal'] ||= {}
node.override['mongodb']['config']['mongod']['storage']['journal']['enabled'] = nil

include_recipe 'sc-mongodb::default'
# include_recipe 'sc-mongodb::user_management'

admin_user = node['mongodb']['admin']['username']
admin_pass = node['mongodb']['admin']['password']
admin_roles = node['mongodb']['admin']['roles']
admin_db = node['mongodb']['admin']['database']

roles_js = admin_roles.map { |r| "'#{r}'" }.join(',')

user_check_cmd = <<-EOH
mongosh --quiet --eval "db.getSiblingDB('#{admin_db}').system.users.find({user: '#{admin_user}'}).count()"
EOH

execute 'create-admin-user' do
  command <<-EOH
    mongosh --quiet --eval "db.getSiblingDB('#{admin_db}').createUser({user: '#{admin_user}', pwd: '#{admin_pass}', roles: [#{roles_js}]})"
  EOH
  not_if do
    cmd = Mixlib::ShellOut.new("mongosh --quiet --eval \"db.getSiblingDB('#{admin_db}').system.users.find({user: '#{admin_user}'}).count()\"")
    cmd.run_command
    cmd.stdout.strip == "1"
  end
  sensitive true
end

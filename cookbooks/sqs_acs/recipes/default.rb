#
# Cookbook:: sqs_acs
# Recipe:: default
#
# Copyright:: 2020, All Rights Reserved.

eporch2_meta_data 'meta_data' do
  name 'sqs'
  action :nothing
end.run_action(:update)

execute 'apt update' do
  action :run
end

include_recipe 'rabbitmq::esl_erlang_package'

include_recipe 'rabbitmq::default'
include_recipe 'rabbitmq::management_ui'
include_recipe 'sqs_acs::ssl'

rabbitmq_user 'admin' do
  password node['metadata']['sqs']['login_password']
  action :add
end

execute 'rabbitmqctl_set_user_tags' do
  command 'rabbitmqctl set_user_tags admin administrator'
  action :run
  user 'rabbitmq'
end

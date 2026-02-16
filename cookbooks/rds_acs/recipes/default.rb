#
# Cookbook Name:: rds_acs
# Recipe:: default
#
# Copyright 2020
#
# All rights reserved - Do Not Redistribute
#

rds_acs_creds 'creds' do
  action :nothing
end.run_action(:get_attribute)

# log "DEBUG: metadata['rdb']: #{node['metadata']['rdb'].inspect}"
# log "DEBUG: run_state['root_pass']: #{node.run_state['root_pass'].inspect}"
# log "DEBUG: run_state['user_pass']: #{node.run_state['user_pass'].inspect}"
# log "DEBUG: run_state['db_user']: #{node.run_state['db_user'].inspect}"
# log "DEBUG: run_state['db_name']: #{node.run_state['db_name'].inspect}"

package 'ca-certificates' do
  action :install
end

include_recipe "rds_acs::#{node['rds_acs']['installation_type']}"

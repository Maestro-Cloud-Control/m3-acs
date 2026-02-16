#
# Cookbook Name:: elastic_stack
# Recipe:: install_kibana
#
# Copyright:: 2025, All Rights Reserved.

package 'kibana' do
  version node['elastic_stack']['components_version']
  action :install
end

# Ensure Kibana user can access Elasticsearch cert dir
group 'elasticsearch' do
  append true
  members ['kibana']
  action :modify
end

certs_dir = node['elastic_stack']['elasticsearch']['certs_dir'] || '/etc/elasticsearch/certs'
ca_cert_path = "#{certs_dir}/rootCA.crt"
password_file = '/etc/elasticsearch/kibana_system_password'

# Load kibana_system password from run_state or file
ruby_block 'load_kibana_password' do
  block do
    if node.run_state['kibana_system_password']
      Chef::Log.info("Using kibana_system password from run_state.")
    elsif ::File.exist?(password_file)
      node.run_state['kibana_system_password'] = ::File.read(password_file).strip
      Chef::Log.info("Loaded kibana_system password from secure file.")
    else
      raise "No kibana_system password found. Run install_elasticsearch first!"
    end
  end
end

template '/etc/kibana/kibana.yml' do
  source 'kibana.yml.erb'
  owner 'root'
  group 'root'
  mode '0644'
  sensitive true
  variables(
    ca_cert_path: "#{node['elastic_stack']['elasticsearch']['certs_dir'] || '/etc/elasticsearch/certs'}/rootCA.crt",
    kibana_password: lazy { node.run_state['kibana_system_password'] }
  )
  notifies :restart, 'service[kibana]', :immediately
end

service 'kibana' do 
  action [:enable, :start]
end

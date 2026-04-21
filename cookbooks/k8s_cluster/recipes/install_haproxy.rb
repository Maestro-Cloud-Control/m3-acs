#
# Cookbook:: k8s_cluster
# Recipe:: prerequisites
#
# Copyright:: 2026, All Rights Reserved.

unique_id = node['metadata']['k8s_cluster']['unique_id']
node_id = node['metadata']['k8s_cluster']['node_id']
hostname = node['metadata']['k8s_cluster']['hostname']
domain = node['metadata']['k8s_cluster']['domain']
use_pki_cert = node['metadata']['k8s_cluster']['use_pki_cert'] == "true"
vault_server_name = node['metadata']['k8s_cluster']['vault_server_name']

ruby_block "Populate k8s server nodes data" do
  block do
    cluster_nodes = node.run_state['k8s_cluster_nodes']
    server_nodes = cluster_nodes.select { |n| n['node_id'] =~ /^server\d+$/ }
    
    k8s_servers_fqdns = server_nodes.map do |n|
      node_hostname = n['hostname']
      node_domain = n['domain'] || domain
      "#{node_hostname}.#{node_domain}"
    end
    
    node.run_state['k8s_servers_fqdns'] = k8s_servers_fqdns.sort
    Chef::Log.info("K8s servers SAN: #{k8s_servers_fqdns.sort}")
  end
  action :run
end

package 'haproxy' do
  action :install
end

directory '/run/haproxy' do
  owner node['haproxy']['user']
  group node['haproxy']['group']
  mode '0700'
  action :create
end


if node['platform_family'] == 'rhel'
  # Ensure haproxy service is started after network is up
  execute 'set haproxy service capabilities' do
    command <<-EOH
      setcap cap_net_bind_service=+ep /usr/sbin/haproxy;
      semanage port -a -t http_port_t -p tcp 6443;
      semanage port -a -t http_port_t -p tcp 7000;
      setsebool -P haproxy_connect_any 1
    EOH
    action :run
  end

  execute 'Open HAProxy ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=6443/tcp
    firewall-cmd --permanent --add-port=7000/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end

# Generate stats password once and store it
ruby_block 'generate_stats_password' do
  block do
    unless node['haproxy']['stats_password']
      node.normal['haproxy']['stats_password'] = SecureRandom.hex(16)
      node.save
    end
  end
  action :run
end

# Generate HAProxy configuration
template node['haproxy']['config_file'] do
  source 'haproxy.cfg.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    stats_password: lazy { node['haproxy']['stats_password'] },
    rke2_servers: lazy { node.run_state['k8s_servers_fqdns'] },
    rke2_port: 6443
  )
  action :create
  notifies :restart, 'service[haproxy]', :delayed
end

# Enable and start HAProxy
service 'haproxy' do
  action [:enable, :start]
end

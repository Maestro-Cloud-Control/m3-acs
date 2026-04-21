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
token = "#{node['metadata']['k8s_cluster']['token1']}:#{node['metadata']['k8s_cluster']['token2']}"
node.normal['k8s_cluster']['server_ready'] = 'false' if node_id == 'server1'
node.save

if node['platform_family'] == 'rhel'
  package 'kernel-modules-extra'
end

execute "Install RKE2" do
  command "curl -sfL https://get.rke2.io | #{node_id =~ /^worker\d+$/ ? 'INSTALL_RKE2_TYPE=agent' : ''} INSTALL_RKE2_VERSION=#{node['k8s_cluster']['rke2_version']} sh -"
  not_if { ::File.exist?('/var/lib/rancher/rke2/bin/kubectl') }
end

directory node['k8s_cluster']['config_dir'] do
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  recursive true
end

mount_path node['k8s_cluster']['mount_dir'] do
  device node['k8s_cluster']['data_device']
  fstype 'ext4'
  mount_options 'defaults'
  owner 'root'
  group 'root'
  action :mount
  only_if { node['metadata']['k8s_cluster']['add_data_volume'] == 'true' }
end

ruby_block "Populate k8s server nodes data" do
  block do
    cluster_nodes = node.run_state['k8s_cluster_nodes']
    server_nodes = cluster_nodes.select { |n| n['node_id'] =~ /^(server\d+|haproxy)$/ }
    
    k8s_servers_fqdns = server_nodes.map do |n|
      node_hostname = n['hostname']
      node_domain = n['domain'] || domain
      "#{node_hostname}.#{node_domain}"
    end
    k8s_servers_ips = server_nodes.map { |n| n['ipaddress'] }
    k8s_servers_san = k8s_servers_fqdns + k8s_servers_ips
    
    node.run_state['k8s_servers_san'] = k8s_servers_san
    Chef::Log.info("K8s servers SAN: #{k8s_servers_san}")
  end
  action :run
  only_if { node_id =~ /^server\d+$/ }
end

template node['k8s_cluster']['config_file'] do
  source 'rke2_config.yaml.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    node_name: hostname,
    server_ip: node_id != 'server1' ? lazy { node.run_state['k8s_cluster_nodes'].find { |n| n['node_id'] == 'server1' }['ipaddress'] } : nil,
    token: token,
    domains: node_id =~ /^server\d+$/ ? lazy { node.run_state['k8s_servers_san'] } : nil,
    node_ip: node['ipaddress'],
    service_cidr: node['k8s_cluster']['service_cidr'],
    cluster_cidr: node['k8s_cluster']['cluster_cidr']
  )
  sensitive true
end

if node_id == 'server1'
  service 'rke2-server' do
    action [:enable, :start]
  end
  node.normal['k8s_cluster']['server_ready'] = 'true'
else
  ruby_block "Wait for server1 to be ready" do
    block do
      require 'chef/search/query'
      query = Chef::Search::Query.new
      tries = 0
      server_ready = nil
      until server_ready == 'true' || tries >= 30
        search_result = query.search(:node, "roles:k8s_cluster AND metadata_k8s_cluster_unique_id:#{unique_id} AND metadata_k8s_cluster_node_id:server1 AND k8s_cluster_server_ready:true")
        unless search_result.first.empty?
          server_ready = search_result.first.first['k8s_cluster']['server_ready']
        end
        Chef::Log.info("Waiting for server1 node become ready...#{server_ready}")
        sleep 10
        tries += 1
      end

      raise 'Node server1 readiness check timed out.' if server_ready != 'true'
      Chef::Log.info("Node server1 ready.")
    end
    action :run
  end
end

case node_id
when /^server\d+$/
  service 'rke2-server' do
    action [:enable, :start]
  end

  execute 'Persist kubectl in bashrc' do
    command "export PATH=$PATH:/var/lib/rancher/rke2/bin"
    not_if "echo $PATH | grep -q '/var/lib/rancher/rke2/bin'"
  end

  execute 'Persist KUBECONFIG in bashrc' do
    command "echo 'export KUBECONFIG=/etc/rancher/rke2/rke2.yaml' >> /root/.bashrc"
    not_if "grep -q 'export KUBECONFIG=/etc/rancher/rke2/rke2.yaml' /root/.bashrc"
  end
when /^worker\d+$/
  service 'rke2-agent' do
    action [:enable, :start]
  end
end



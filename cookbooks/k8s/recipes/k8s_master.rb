#
# Cookbook:: k8s
# Recipe:: k8s master
#
# Copyright:: 2023, All Rights Reserved.

bash 'run RKE2 installer' do
  code <<-EOH
    curl -sfL https://get.rke2.io | sh
  EOH
  action :run
end

# The rke2-server service will be installed. The rke2-server service will be configured to restart after the node reboots automatically or if the process crashes or is killed.
# Additional utilities will be installed at /var/lib/rancher/rke2/bin/. They include: kubectl, crictl, and ctr. Note that these are not on your path by default.
# Two cleanup scripts, rke2-killall.sh and rke2-uninstall.sh, will be installed to the path at:
# /usr/local/bin for regular file systems
# /opt/rke2/bin for read-only and brtfs file systems

# INSTALL_RKE2_TAR_PREFIX/bin if INSTALL_RKE2_TAR_PREFIX is set
# A kubeconfig file will be written to /etc/rancher/rke2/rke2.yaml.
# A token that can be used to register other server or agent nodes will be created at /var/lib/rancher/rke2/server/node-token

service 'rke2-server' do
  supports restart: true, reload: true, status: true
  action [:enable, :start]
end

# # Add the Kubernetes APT repository
# apt_repository 'kubernetes' do
#   uri 'https://apt.kubernetes.io/'
#   keyserver 'keyserver.ubuntu.com'
#   key 'B53DC80D13EDEF05'
#   distribution 'kubernetes-xenial'
#   components ['main']
#   action :add
#   cache_rebuild true
# end

# # Install kubectl package
# apt_package 'kubectl' do
#   action :install
# end

chefserver = URI.parse(Chef::Config.chef_server_url) 
node.override['lastrun']['state'] = 'success'
some_magic = JSON.parse(node['_out'].to_json)

k8s_node_token = if File.exist?('/var/lib/rancher/rke2/server/node-token')
  File.read('/var/lib/rancher/rke2/server/node-token')
end

# export KUBECONFIG=/etc/rancher/rke2/rke2.yaml
ENV['KUBECONFIG'] = '/etc/rancher/rke2/rke2.yaml'

http_request 'custom call orch' do
  action :post
  url node['metadata']['common']['last_run']
  # ignore_failure true

  message ({
    name: node['name'],
    state: node['lastrun']['state'],
    chefserver: chefserver.host,
    node_data: {
      name: node['name'],
      meta: {
        k8s_node_token: k8s_node_token,
        k8s_master_ipaddress: node['ipaddress']
      },
      state: node['lastrun']['state'],
      chefserver: chefserver.host,
      node_roles: node['roles'],
      node_status: some_magic
    }
  }.to_json)
end

# comment -- cant write databag ...

# my_data_bag_item = {
#   'id' => 'k8s_config',
#   'token' => node['k8s']['node']['token']
# }

# chef_data_bag_item 'k8s_config' do
#   data_bag 'k8s_config'
#   raw_json my_data_bag_item
#   action :create 
# end

# require 'chef'

# databag_item = Chef::DataBagItem.new
# databag_item.data_bag("k8s_config")
# databag_item.raw_data = my_data_bag_item
# databag_item.save

# execute kubectl
# export KUBECONFIG=/etc/rancher/rke2/rke2.yaml
# /var/lib/rancher/rke2/bin/kubectl get node


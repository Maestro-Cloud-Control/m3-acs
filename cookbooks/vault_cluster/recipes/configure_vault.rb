require 'base64'

configure_ssl = node['metadata']['vault_cluster']['configure_ssl'] == 'true'
domain = node['metadata']['vault_cluster']['domain']
unique_id = node['metadata']['vault_cluster']['unique_id']
node_id = node['metadata']['vault_cluster']['node_id']
vault_dns = "vault#{node_id}.#{domain}"
configure_pki = node['metadata']['vault_cluster']['configure_pki'] == 'true'
use_provided_cert = node['metadata']['vault_cluster']['use_provided_cert'] == 'true'
role_name = 'vault_cluster'

# Use cluster_data resource from eporch2 cookbook for cluster discovery and /etc/hosts management
cluster_data 'wait_for_vault_nodes' do
  query "roles:#{role_name} AND metadata_vault_cluster_unique_id:#{unique_id}"
  chef_role role_name
  minimum_nodes 3
  wait_for_nodes true
  action :wait
end

cluster_data 'discover_vault_nodes' do
  query "roles:#{role_name} AND metadata_vault_cluster_unique_id:#{unique_id}"
  chef_role role_name
  output_attribute 'vault_cluster_nodes'
  update_hosts true
  action :update
end

if configure_ssl && use_provided_cert
  directory "#{node['vault_cluster']['certs_dir']}/CAs" do
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    mode '0755'
    recursive true
    action :create
  end

  file "#{node['vault_cluster']['certs_dir']}/CAs/public.crt" do
    content Base64.decode64(node['metadata']['vault_cluster']['provided_ca'])
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    mode '0640'
    not_if { ::File.exist?("#{node['vault_cluster']['certs_dir']}/CAs/public.crt") }
  end

  file "#{node['vault_cluster']['certs_dir']}/fullchain.crt" do
    content Base64.decode64(node['metadata']['vault_cluster']['provided_fullchain'])
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    mode '0640'
    not_if { ::File.exist?("#{node['vault_cluster']['certs_dir']}/fullchain.crt") }
  end

  file "#{node['vault_cluster']['certs_dir']}/public.crt" do
    content Base64.decode64(node['metadata']['vault_cluster']['provided_fullchain'])
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    mode '0640'
    not_if { ::File.exist?("#{node['vault_cluster']['certs_dir']}/public.crt") }
  end

  file "#{node['vault_cluster']['certs_dir']}/private.key" do
    content Base64.decode64(node['metadata']['vault_cluster']['provided_privkey'])
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    mode '0600'
    not_if { ::File.exist?("#{node['vault_cluster']['certs_dir']}/private.key") }
  end
end

if configure_ssl && !use_provided_cert
  # Use ssl_certs resource from eporch2 cookbook for certificate management
  # Create CA certificate (node 1 generates, others retrieve)
  ssl_certs 'vault_cluster_ca' do
    ca_name 'Vault Root CA'
    output_dir node['vault_cluster']['certs_dir']
    cluster true
    node_id node_id
    unique_id unique_id
    role_name role_name
    key_size 4096
    validity_days 3650
    organization 'Vault Cluster'
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    action :create_ca
  end
  
  # Generate server certificate with SAN
  ssl_certs 'vault_server_cert' do
    output_dir node['vault_cluster']['certs_dir']
    common_name vault_dns
    san_dns [
      vault_dns,
      "*.#{domain}",
      'localhost'
    ]
    san_ip [
      node['ipaddress'],
      '127.0.0.1'
    ]
    cert_name 'server'
    cert_validity_days 3650
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    action :generate_cert
  end
  
  # Generate client certificate
  ssl_certs 'vault_client_cert' do
    output_dir "#{node['vault_cluster']['certs_dir']}/client"
    ca_dir node['vault_cluster']['certs_dir']
    common_name "vault-client-#{node_id}"
    san_dns ["vault-client-#{node_id}.#{domain}"]
    cert_name 'client'
    cert_validity_days 3650
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    action :generate_cert
  end
  
  # Create CAs directory and copy CA certificate
  directory "#{node['vault_cluster']['certs_dir']}/CAs" do
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    mode '0755'
    action :create
  end
  
  execute 'copy_ca_to_CAs_dir' do
    command "cp #{node['vault_cluster']['certs_dir']}/ca.crt #{node['vault_cluster']['certs_dir']}/CAs/public.crt"
    creates "#{node['vault_cluster']['certs_dir']}/CAs/public.crt"
    action :run
  end
  
  # Rename server cert and key to match old naming convention
  execute 'rename_server_cert' do
    command "cp #{node['vault_cluster']['certs_dir']}/server.crt #{node['vault_cluster']['certs_dir']}/public.crt"
    creates "#{node['vault_cluster']['certs_dir']}/public.crt"
    action :run
  end
  
  execute 'rename_server_key' do
    command "cp #{node['vault_cluster']['certs_dir']}/server.key #{node['vault_cluster']['certs_dir']}/private.key"
    creates "#{node['vault_cluster']['certs_dir']}/private.key"
    action :run
  end
  
  # Rename client cert and key to match old naming convention
  execute 'rename_client_cert' do
    command "cp #{node['vault_cluster']['certs_dir']}/client/client.crt #{node['vault_cluster']['certs_dir']}/client/public.crt"
    creates "#{node['vault_cluster']['certs_dir']}/client/public.crt"
    action :run
  end
  
  execute 'rename_client_key' do
    command "cp #{node['vault_cluster']['certs_dir']}/client/client.key #{node['vault_cluster']['certs_dir']}/client/private.key"
    creates "#{node['vault_cluster']['certs_dir']}/client/private.key"
    action :run
  end
  
  # Create fullchain certificate (server cert + CA)
  execute 'create_fullchain_cert' do
    command "cat #{node['vault_cluster']['certs_dir']}/public.crt #{node['vault_cluster']['certs_dir']}/CAs/public.crt > #{node['vault_cluster']['certs_dir']}/fullchain.crt"
    creates "#{node['vault_cluster']['certs_dir']}/fullchain.crt"
    action :run
  end
  
  file "#{node['vault_cluster']['certs_dir']}/fullchain.crt" do
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    mode '0640'
    action :touch
  end
end

# Create audit log directory and pre-create audit.log with correct ownership
# Vault must be able to write to this file from the very first start
directory node['vault_cluster']['log_dir'] do
  owner node['vault_cluster']['user']
  group node['vault_cluster']['group']
  mode '0750'
  recursive true
  action :create
end

file "#{node['vault_cluster']['log_dir']}/audit.log" do
  owner node['vault_cluster']['user']
  group node['vault_cluster']['group']
  mode '0640'
  action :create_if_missing
end

template "#{node['vault_cluster']['config_dir']}/config.hcl" do
  source 'config.hcl.erb'
  owner node['vault_cluster']['user']
  group node['vault_cluster']['group']
  mode '0750'
  sensitive true
  variables(
    bind_address: "0.0.0.0",
    api_port: node['metadata']['vault_cluster']['api_port'],
    cluster_port: node['metadata']['vault_cluster']['cluster_port'],
    ssl_enabled: configure_ssl,
    tls_cert_file: "#{node['vault_cluster']['certs_dir']}/fullchain.crt",
    tls_key_file: "#{node['vault_cluster']['certs_dir']}/private.key",
    tls_min_version: "tls12",
    data_path: node['vault_cluster']['data_dir'],
    node_id: node['metadata']['vault_cluster']['node_id'],
    protocol: configure_ssl ? "https" : "http",
    node_dns: configure_ssl ? vault_dns : node['fqdn'],
    node_ip: node['ipaddress'],
    unauthenticated_metrics_access: node['vault_cluster']['unauthenticated_metrics_access']
  )
  action :create
  not_if { File.exist?("#{node['vault_cluster']['config_dir']}/config.hcl") }
end

template "/etc/systemd/system/vault.service" do
  source 'vault.service.erb'
  mode '0750'
  sensitive true
  variables(
    config_path: "#{node['vault_cluster']['config_dir']}/config.hcl",
    log_path: "#{node['vault_cluster']['log_dir']}/vault.log"
  )
  action :create
end

execute 'systemctl daemon-reload' do
  command 'systemctl daemon-reload'
  action :run
end

service 'vault' do
  action [:enable, :start]
end

# Configure firewall for RHEL-like systems
if platform_family?('rhel', 'fedora', 'amazon')
  api_port = node['metadata']['vault_cluster']['api_port']
  cluster_port = node['metadata']['vault_cluster']['cluster_port']
 
  execute "firewall-cmd add vault api port #{api_port}" do
    command "firewall-cmd --permanent --add-port=#{api_port}/tcp && firewall-cmd --reload"
    not_if "firewall-cmd --list-ports | grep -q '#{api_port}/tcp'"
  end
  
  # Add firewall rule for Vault cluster port
  execute "firewall-cmd add vault cluster port #{cluster_port}" do
    command "firewall-cmd --permanent --add-port=#{cluster_port}/tcp && firewall-cmd --reload"
    not_if "firewall-cmd --list-ports | grep -q '#{cluster_port}/tcp'"
  end
  
  Chef::Log.info("Firewall rules added for Vault API port #{api_port} and cluster port #{cluster_port}")
end


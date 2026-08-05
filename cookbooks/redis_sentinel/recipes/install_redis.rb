#
# Cookbook:: redis_sentinel
# Recipe:: install_redis
#
# Copyright:: 2025, The Authors, All Rights Reserved.
# Redis Installation and Configuration (Master and Replica)

configure_ssl = node['metadata']['redis_sentinel']['configure_ssl'] == 'true'
domain = node['metadata']['redis_sentinel']['domain']
unique_id = node['metadata']['redis_sentinel']['unique_id']
node_id = node['metadata']['redis_sentinel']['node_id']
hostname = node['metadata']['redis_sentinel']['hostname']
port = node['metadata']['redis_sentinel']['port'] || 6379
use_pki_cert = node['metadata']['redis_sentinel']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['redis_sentinel']['vault_service_name']
is_master = node_id == '1'

package 'redis' do
  version node['redis_sentinel']['version']
  action :install
end

cookbook_file "/usr/local/bin/redis-cli" do
  source 'redis-cli'
  owner 'root'
  group 'root'
  mode '0755'
  action :create
end

if node['metadata']['redis_sentinel']['add_data_volume'] == 'true'
  mount_path node['redis_sentinel']['data_dir'] do
    device node['redis']['data_volume_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner 'redis'
    group 'redis'
    action :mount
  end
end

directory node['redis_sentinel']['data_dir'] do
  owner 'redis'
  group 'redis'
  mode '0755'
  action :create
end

directory node['redis_sentinel']['log_dir'] do
  owner 'redis'
  group 'redis'
  mode '0755'
  action :create
end

directory node['redis_sentinel']['config_dir'] do
  recursive true
  owner 'redis'
  group 'redis'
  mode '0750'
  action :create
end

if node['platform_family'] == 'rhel'
  execute 'Open ports in firewall' do
    command lazy {
      ports = [port]
      ports << (port.to_i + 1) if configure_ssl
      <<-EOF
      firewall-cmd --permanent --add-port=#{ports.join('/tcp --add-port=')}/tcp
      firewall-cmd --reload
      EOF
    }
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end

  execute 'Add custom port to SEmanage' do
    command lazy {
      if configure_ssl
        "semanage port -a -t redis_port_t -p tcp #{port} || true; semanage port -a -t redis_port_t -p tcp #{port.to_i + 1} || true"
      else
        "semanage port -a -t redis_port_t -p tcp #{port} || true"
      end
    }
    action :run
  end
end

# SSL Certificate setup
if configure_ssl
  if use_pki_cert
    # Use Vault PKI certificates
    ruby_block 'Retrieve Vault PKI credentials' do
      block do
        extend Eporch2::Helpers
        vault_details = find_vault_pki_service(vault_service_name)
        node.run_state['vault_pki_token'] = vault_details[:token]
        node.run_state['vault_pki_url'] = vault_details[:url]
        Chef::Log.info("Using Vault PKI server at #{vault_details[:url]}")
      end
      action :run
    end

    vault_certificates "#{hostname}.#{domain}" do
      certificate_type 'subdomain'
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      fqdn "#{hostname}.#{domain}"
      alt_names ["#{hostname}.#{domain}"]
      ip_sans [node['ipaddress']]
      output_dir "#{node['redis_sentinel']['config_dir']}/ssl"
      cert_filename 'server.crt'
      key_filename 'server.key'
      ca_filename 'ca.crt'
      owner 'redis'
      group 'redis'
      mode '0600'
      action :create
    end
  else
    # Use ssl_certs resource for self-signed certificates
    ssl_certs 'redis_cluster_ca' do
      ca_name 'Redis Cluster Root CA'
      output_dir "#{node['redis_sentinel']['config_dir']}/ssl"
      cluster true
      node_id node_id
      unique_id unique_id
      role_name 'redis_sentinel'
      key_size 4096
      validity_days 3650
      organization 'Redis Cluster'
      owner 'redis'
      group 'redis'
      action :create_ca
    end

    # Generate server certificate
    ssl_certs 'redis_server_cert' do
      output_dir "#{node['redis_sentinel']['config_dir']}/ssl"
      common_name "#{hostname}.#{domain}"
      san_dns ["#{hostname}.#{domain}"]
      san_ip [node['ipaddress']]
      cert_name 'server'
      cert_validity_days 3650
      owner 'redis'
      group 'redis'
      action :generate_cert
    end

    # Generate client certificate
    ssl_certs 'redis_client_cert' do
      output_dir "#{node['redis_sentinel']['config_dir']}/ssl/client"
      ca_dir "#{node['redis_sentinel']['config_dir']}/ssl"
      common_name "redis-client-#{node_id}"
      san_dns ["redis-client-#{node_id}.#{domain}"]
      cert_name 'client'
      cert_validity_days 3650
      owner 'redis'
      group 'redis'
      action :generate_cert
    end


  end
end

# Get master hostname for replica configuration (use DNS)
if !is_master
  ruby_block 'Get master hostname from cluster_data' do
    block do
      cluster_nodes = node.run_state['redis_cluster_nodes']
      if cluster_nodes && !cluster_nodes.empty?
        # Find master by hostname pattern (hostname ends with '1')
        master_node = cluster_nodes.find { |n| n['hostname'] =~ /1$/ }
        if master_node
          node.run_state['redis_master_host'] = master_node['fqdn'] || "#{master_node['hostname']}.#{master_node['domain']}"
          Chef::Log.info("Found Redis master at #{node.run_state['redis_master_host']}")
        else
          raise 'Could not find Redis master node in cluster_data (expected hostname ending with 1)'
        end
      else
        raise 'Cluster data is empty or not populated'
      end
    end
    action :run
  end
end

file "#{node['redis_sentinel']['config_dir']}/.redis.conf.created" do
  content 'Redis configuration created'
  owner 'redis'
  group 'redis'
  mode '0644'
  action :nothing
end

template "#{node['redis_sentinel']['config_dir']}/redis.conf" do
  source 'redis.conf.erb'
  owner 'redis'
  group 'redis'
  mode '0640'
  variables lazy {
    {
      auth_password: node['metadata']['redis_sentinel']['auth_password'],
      master_auth_password: node['metadata']['redis_sentinel']['auth_password'],
      replica_of: is_master ? nil : "#{node.run_state['redis_master_host']} #{configure_ssl ? port.to_i + 1 : port}",
      logfile: "#{node['redis_sentinel']['log_dir']}/redis-server.log",
      work_dir: node['redis_sentinel']['data_dir'],
      port: configure_ssl ? 0 : port,
      ssl_enabled: configure_ssl,
      announce_ip: "#{hostname}.#{domain}",
      tls_port: configure_ssl ? (port.to_i + 1).to_s : nil,
      tls_cert_file: configure_ssl ? "#{node['redis_sentinel']['config_dir']}/ssl/server.crt" : nil,
      tls_key_file: configure_ssl ? "#{node['redis_sentinel']['config_dir']}/ssl/server.key" : nil,
      tls_ca_cert_file: configure_ssl ? "#{node['redis_sentinel']['config_dir']}/ssl/ca.crt" : nil,
      tls_protocols: configure_ssl ? node['redis_sentinel']['tls_protocols'] : nil,
      tls_ciphers: configure_ssl ? node['redis_sentinel']['tls_ciphers'] : nil
    }
  }
  not_if { ::File.exist?("#{node['redis_sentinel']['config_dir']}/.redis.conf.created") }
  notifies :create, "file[#{node['redis_sentinel']['config_dir']}/.redis.conf.created]", :immediately
  notifies :restart, 'service[redis]', :delayed
end

service 'redis' do
  action [:enable, :start]
end

ruby_block 'build service_secret' do
  block do
    require 'base64'
    require 'json'

    cluster_nodes = node.run_state['redis_cluster_nodes']
    ssl_dir       = "#{node['redis_sentinel']['config_dir']}/ssl"
    tls_port      = (port.to_i + 1).to_s
    active_port   = configure_ssl ? tls_port : port.to_s

    redis_nodes = cluster_nodes.select { |n| n['hostname'] =~ /\d+$/ }.sort_by { |n| n['hostname'] }
    primary_fqdn = redis_nodes.first['fqdn']

    secrets = {
      'username'      => 'default',
      'password'      => node['metadata']['redis_sentinel']['auth_password'],
      'port'          => active_port,
      'sentinel_port' => "2#{active_port}",
      'address'       => primary_fqdn,
      'address_port'  => "#{primary_fqdn}:#{active_port}",
    }

    redis_nodes.each_with_index do |n, idx|
      key = idx == 0 ? 'address' : "address#{idx + 1}"
      secrets[key] = n['fqdn']
    end

    if configure_ssl
      secrets['cacert'] = Base64.strict_encode64(::File.read("#{ssl_dir}/ca.crt"))
      secrets['cert']   = Base64.strict_encode64(::File.read("#{ssl_dir}/server.crt"))
      secrets['key']    = Base64.strict_encode64(::File.read("#{ssl_dir}/server.key"))
    end

    node.run_state['service_secret'] = secrets
  end
  only_if { node_id == '1' }
end

file '/etc/cinc/service_secret.json' do
  owner     'root'
  group     'root'
  mode      '0600'
  sensitive true
  content   lazy { JSON.pretty_generate(node.run_state['service_secret']) }
  action    :create
  only_if { node_id == '1' }
end
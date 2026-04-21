#
# Cookbook:: redis
# Recipe:: install_redis
#
# Copyright:: 2026, The Authors, All Rights Reserved.
# Redis Installation and Configuration (Master and Replica)

hostname = node['metadata']['redis']['hostname']
domain = node['metadata']['redis']['domain']
configure_ssl = node['metadata']['redis']['configure_ssl'] == 'true'
port = node['metadata']['redis']['port'] || 6379
use_pki_cert = node['metadata']['redis']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['redis']['vault_service_name']

package 'redis' do
  version node['redis']['version']
  action :install
end

cookbook_file "/usr/local/bin/redis-cli" do
  source 'redis-cli'
  owner 'root'
  group 'root'
  mode '0755'
  action :create
end

if node['metadata']['redis']['add_data_volume'] == 'true'
  mount_path node['redis']['data_dir'] do
    device node['redis']['data_volume_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner 'redis'
    group 'redis'
    action :mount
  end
end

directory node['redis']['data_dir'] do
  owner 'redis'
  group 'redis'
  mode '0755'
  action :create
end

directory node['redis']['log_dir'] do
  owner 'redis'
  group 'redis'
  mode '0755'
  action :create
end

directory node['redis']['config_dir'] do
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
      alt_names ["#{hostname}.#{domain}", node['ipaddress']]
      ip_sans [node['ipaddress']]
      output_dir "#{node['redis']['config_dir']}/ssl"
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
      output_dir "#{node['redis']['config_dir']}/ssl"
      cluster true
      node_id node_id
      unique_id unique_id
      role_name 'redis'
      key_size 4096
      validity_days 3650
      organization 'Redis Cluster'
      owner 'redis'
      group 'redis'
      action :create_ca
    end

    # Generate server certificate
    ssl_certs 'redis_server_cert' do
      output_dir "#{node['redis']['config_dir']}/ssl"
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
      output_dir "#{node['redis']['config_dir']}/ssl/client"
      ca_dir "#{node['redis']['config_dir']}/ssl"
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

template "#{node['redis']['config_dir']}/redis.conf" do
  source 'redis.conf.erb'
  owner 'redis'
  group 'redis'
  mode '0640'
  variables lazy {
    {
      auth_password: node['metadata']['redis']['admin_password'],
      logfile: "#{node['redis']['log_dir']}/redis-server.log",
      work_dir: node['redis']['data_dir'],
      port: configure_ssl ? 0 : port,
      ssl_enabled: configure_ssl,
      tls_port: configure_ssl ? (port.to_i + 1).to_s : nil,
      tls_cert_file: configure_ssl ? "#{node['redis']['config_dir']}/ssl/server.crt" : nil,
      tls_key_file: configure_ssl ? "#{node['redis']['config_dir']}/ssl/server.key" : nil,
      tls_ca_cert_file: configure_ssl ? "#{node['redis']['config_dir']}/ssl/ca.crt" : nil,
      tls_protocols: configure_ssl ? node['redis']['tls_protocols'] : nil,
      tls_ciphers: configure_ssl ? node['redis']['tls_ciphers'] : nil
    }
  }
  notifies :restart, 'service[redis]', :delayed
end

service 'redis' do
  action [:enable, :start]
end

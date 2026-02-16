#
# Cookbook:: jaeger
# Recipe:: install_prerequisites
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Update package cache
hostname = node['metadata']['jaeger']['hostname']
domain = node['metadata']['jaeger']['domain']
configure_ssl = node['metadata']['jaeger']['configure_ssl'] == 'true'
user_pki_cert = node['metadata']['jaeger']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['jaeger']['vault_service_name']

case node['platform_family']
when 'debian'
  apt_update 'update' do
    action :update
  end
when 'rhel', 'amazon'
  execute 'Update YUM repos' do
    command 'yum makecache -y'
    action :run
  end
end

# Install required packages
base_packages = %w[curl wget tar gzip nginx]

# Add platform-specific packages for htpasswd tool
case node['platform_family']
when 'debian'
  base_packages << 'apache2-utils'  # Contains htpasswd on Debian/Ubuntu
when 'rhel', 'amazon'
  base_packages << 'httpd-tools'    # Contains htpasswd on RHEL/CentOS
end

package base_packages do
  action :install
end

# Create jaeger user and group
group node['jaeger']['group'] do
  action :create
end

user node['jaeger']['user'] do
  comment node['jaeger']['usercomm']
  gid node['jaeger']['group']
  home node['jaeger']['home']
  shell '/bin/bash'
  system true
  action :create
end

# Create directories
[
  node['jaeger']['install_dir'],
  node['jaeger']['data_dir'],
  node['jaeger']['log_dir'],
  node['jaeger']['config_dir'],
  node['jaeger']['home']
].each do |dir|
  directory dir do
    owner node['jaeger']['user']
    group node['jaeger']['group']
    mode '0755'
    recursive true
    action :create
  end
end

# # Create SSL certificate directory if SSL is enabled
# directory "#{node['jaeger']['config_dir']}/certs" do
#   owner node['jaeger']['user']
#   group node['jaeger']['group']
#   mode '0755'
#   recursive true
#   action :create
#   only_if { node['metadata']['jaeger']['configure_ssl'] == 'true' }
# end

# Create SSL directory and certificate for nginx if SSL is enabled
if node['metadata']['jaeger']['configure_ssl'] == 'true'
  directory node['jaeger']['ssl']['cert_dir'] do
    owner 'root'
    group 'root'
    mode '0755'
    action :create
  end

  if user_pki_cert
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

    # Retrieve MinIO Let's Encrypt certificate from Vault KV
    vault_certificates "#{hostname}.#{domain}" do
      certificate_type 'letsencrypt'
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      kv_secret_path "*.#{domain}"
      output_dir node['jaeger']['ssl']['cert_dir']
      cert_filename 'jaeger.crt'
      key_filename 'jaeger.key'
      ca_filename 'ca.crt'
      owner 'root'
      group 'root'
      mode '0644'
      action :create
    end
  else
    server_name = node['metadata']['jaeger']['domain'].to_s.empty? ? node['metadata']['common']['fqdn'] : "#{node['metadata']['jaeger']['hostname']}.#{node['metadata']['jaeger']['domain']}"
    execute 'generate_nginx_ssl_cert' do
      command <<-EOH
        openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout #{node['jaeger']['ssl']['key_file']} \
        -out #{node['jaeger']['ssl']['cert_file']} \
        -subj "/C=US/ST=State/L=City/O=Organization/OU=OrgUnit/CN=#{server_name}"
      EOH
      creates node['jaeger']['ssl']['cert_file']
      action :run
    end
  end

  
end

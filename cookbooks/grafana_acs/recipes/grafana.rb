#
# Cookbook:: grafana_acs
# Recipe:: default
#
# Copyright:: 2026, The Authors, All Rights Reserved.

hostname = node['metadata']['grafana_acs']['hostname']
domain = node['metadata']['grafana_acs']['domain']
configure_ssl = node['metadata']['grafana_acs']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['grafana_acs']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['grafana_acs']['vault_service_name']

case node['platform_family']
when 'rhel', 'fedora', 'amazon'
  execute 'Update YUM repos' do
    command 'yum makecache -y'
    action :run
  end
when 'debian', 'ubuntu'
  apt_update 'update' do
    ignore_failure true
    action :update
  end
end

grafana_install 'grafana'

remote_directory '/var/lib/grafana/dashboards' do
  source 'dashboards'
  owner 'grafana'
  group 'grafana'
  mode '0755'
  files_mode '0644'
  files_group 'grafana'
  files_owner 'grafana'
  action :create_if_missing
  sensitive true
end

template '/etc/grafana/provisioning/dashboards/init_dashboards.yml' do
  source 'init_dashboards.yml.erb'
  owner 'grafana'
  group 'grafana'
  mode '0644'
  action :create
end

service 'grafana-server' do
  action [:enable, :start]
  subscribes :restart, ['template[/etc/grafana/grafana.ini]', 'template[/etc/grafana/ldap.toml]'], :delayed
end

# Open firewall port for Grafana on RHEL
if node['platform_family'] == 'rhel'
  execute 'Open Grafana port in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=3000/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end

  execute 'Add SELinux port exception for Grafana' do
    command 'semanage port -a -t http_port_t -p tcp 3000 || semanage port -m -t http_port_t -p tcp 3000'
    action :run
    only_if { `getenforce`.chomp != 'Disabled' }
  end
end

if configure_ssl && use_pki_cert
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

  directory '/etc/grafana/ssl' do  
    owner 'grafana'
    group 'grafana'
    mode '0755'
    recursive true
    action :create
  end

  # Retrieve MinIO Let's Encrypt certificate from Vault KV
  vault_certificates domain do
    certificate_type 'letsencrypt'
    pki_server_uri lazy { node.run_state['vault_pki_url'] }
    access_token lazy { node.run_state['vault_pki_token'] }
    kv_secret_path "*.#{domain}"
    output_dir '/etc/grafana/ssl'
    cert_filename 'server.crt'
    key_filename 'server.key'
    ca_filename 'ca.crt'
    owner 'grafana'
    group 'grafana'
    mode '0600'
    action :create
  end
end
require 'base64'

hostname = node['metadata']['kiali']['hostname']
domain = node['metadata']['kiali']['domain']
configure_ssl = node['metadata']['kiali']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['kiali']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['kiali']['vault_service_name']

prometheus_url = node['metadata']['kiali']['prometheus_url']
prometheus_admin_username = node['metadata']['kiali']['prometheus_admin_username']
prometheus_admin_password = node['metadata']['kiali']['prometheus_admin_password']
provided_kubeconfig = node['metadata']['kiali']['provided_kubeconfig']

file 'kubeconfig' do
  path "#{node['kiali']['user_dir']}/kubeconfig.yaml"
  content Base64.decode64(provided_kubeconfig)
  owner node['kiali']['user']
  group node['kiali']['group']
  mode '0600'
end

template "#{node['kiali']['config_dir']}/kiali-cr.yaml" do
  source 'kiali.yaml.erb'
  owner node['kiali']['user']
  group node['kiali']['group']
  mode '0644'
  variables(
    prometheus_url: prometheus_url,
    prometheus_admin_username: prometheus_admin_username,
    prometheus_admin_password: prometheus_admin_password
  ) 
  action :create_if_missing
end

template '/etc/systemd/system/kiali.service' do
  source 'kiali.service.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    user: node['kiali']['kiali_user'],
    kubeconfig: "#{node['kiali']['user_dir']}/kubeconfig.yaml",
    config: "#{node['kiali']['config_dir']}/kiali-cr.yaml"
  )
  notifies :run, 'execute[systemctl-daemon-reload]', :immediately
end

execute 'systemctl-daemon-reload' do
  command 'systemctl daemon-reload'
  action :nothing
end

if configure_ssl
  directory node['kiali']['certs_dir'] do
    owner node['kiali']['user']
    group node['kiali']['group']
    mode '0755'
    action :create
  end

  if use_pki_cert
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

    # Retrieve Let's Encrypt certificate from Vault KV
    vault_certificates "#{hostname}.#{domain}" do
      certificate_type 'external'
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      kv_secret_path "*.#{domain}"
      output_dir node['kiali']['certs_dir']
      cert_filename 'public.crt'
      key_filename 'private.key'
      ca_filename 'ca.crt'
      owner 'root'
      group 'root'
      mode '0644'
      action :create
    end
  else
    # Use ssl_certs resource for self-signed certificates
    ssl_certs 'CA' do
      ca_name 'Root CA'
      output_dir node['kiali']['certs_dir']
      cluster false
      key_size 4096
      validity_days 3650
      organization 'Kiali Server'
      owner 'root'
      group 'root'
      action :create_ca
    end

    ssl_certs 'Kiali Server' do
      output_dir node['kiali']['certs_dir']
      ca_dir node['kiali']['certs_dir']
      common_name "#{hostname}.#{domain}"
      san_dns [
        "#{hostname}.#{domain}"
      ]
      cert_filename 'public.crt'
      key_filename 'private.key'
      cert_validity_days 3650
      owner 'root'
      group 'root'
      action :generate_cert
    end
  end
end

service 'kiali' do
  action [:enable, :start]
end
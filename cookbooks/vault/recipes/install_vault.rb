port = node['metadata']['vault']['port'] || 8200
domains = [node['metadata']['vault']['domain'], node['fqdn'], 'localhost'].compact.uniq
unique_id = node['metadata']['vault']['unique_id']
hostname = node['metadata']['vault']['hostname']
domain = node['metadata']['vault']['domain']
configure_ssl = node['metadata']['vault']['configure_ssl'] == 'true'
configure_pki = node['metadata']['vault']['configure_pki'] == 'true'
use_provided_cert = node['metadata']['vault']['use_provided_cert'] == 'true'

user node['vault']['user'] do
  comment node['vault']['usercomm']
  system true
  manage_home false
end

group node['vault']['group'] do
  members node['vault']['user']
  action :create
end

if node['metadata']['vault']['add_data_volume'] == 'true'
  mount_path node['vault']['dir'] do
    device node['vault']['add_data_volume_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['vault']['user']
    group node['vault']['group']
    action :mount
  end
else
  directory node['vault']['dir'] do
    owner node['vault']['user']
    group node['vault ']['group']
    mode '0700'
    action :create
    recursive true
  end
end

directory node['vault']['dir'] do
  owner node['vault']['user']
  group node['vault']['group']
  mode '0750'
  action :create
  recursive true
end

if configure_ssl && use_provided_cert
  directory "#{node['vault']['certs_dir']}/CAs" do
    owner node['vault']['user']
    group node['vault']['group']
    mode '0755'
    recursive true
    action :create
  end

  file "#{node['vault']['certs_dir']}/CAs/public.crt" do
    content Base64.decode64(node['metadata']['vault']['provided_ca'])
    owner node['vault']['user']
    group node['vault']['group']
    mode '0640'
    not_if { ::File.exist?("#{node['vault']['certs_dir']}/CAs/public.crt") }
  end

  file "#{node['vault']['certs_dir']}/fullchain.crt" do
    content Base64.decode64(node['metadata']['vault']['provided_fullchain'])
    owner node['vault']['user']
    group node['vault']['group']
    mode '0640'
    not_if { ::File.exist?("#{node['vault']['certs_dir']}/fullchain.crt") }
  end

  file "#{node['vault']['certs_dir']}/public.crt" do
    content Base64.decode64(node['metadata']['vault']['provided_fullchain'])
    owner node['vault']['user']
    group node['vault']['group']
    mode '0640'
    not_if { ::File.exist?("#{node['vault']['certs_dir']}/public.crt") }
  end

  file "#{node['vault']['certs_dir']}/private.key" do
    content Base64.decode64(node['metadata']['vault']['provided_privkey'])
    owner node['vault']['user']
    group node['vault']['group']
    mode '0600'
    not_if { ::File.exist?("#{node['vault']['certs_dir']}/private.key") }
  end
end

# Create SSL certificates only if SSL and certs not provided
if configure_ssl && !use_provided_cert
  if use_provided_cert
  vault_certs node['vault']['certs_dir'] do
    ca_common_name 'Vault Root CA'
    server_common_name node['fqdn']
    client_common_name 'Vault Client Certificate'
    key_size 2048
    ca_validity_days 3650
    cert_validity_days 365
    owner node['vault']['user']
    group node['vault']['group']
    domain node['metadata']['vault']['domain']
    san_dns domains
    action :create
    not_if { ::File.exist?("#{node['vault']['certs_dir']}/server.crt") }
  end
end

hashicorp_vault_install 'package' do
  action :upgrade
end

hashicorp_vault_config_global 'vault' do
  sensitive false
  owner node['vault']['user']
  group node['vault']['group']
  # telemetry(
  #   statsite_address: '127.0.0.1:8125',
  #   disable_hostname: true
  # )
  notifies :restart, 'hashicorp_vault_service[vault]', :delayed
  action :create
end

if node['platform_family'] == 'rhel'
  execute 'Open ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=#{port}/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end

hashicorp_vault_config_listener 'tcp' do
  owner node['vault']['user']
  group node['vault']['group']
  if configure_ssl
    options(
      'address' => "0.0.0.0:#{port}",
      'tls_disable' => false,
      'tls_cert_file' => "#{node['vault']['certs_dir']}/server.crt",
      'tls_key_file' => "#{node['vault']['certs_dir']}/server.key",
      'tls_ca_file' => "#{node['vault']['certs_dir']}/rootCA.crt",
      'tls_min_version' => 'tls12'
    )
  else
    options(
      'address' => "0.0.0.0:#{port}",
      'tls_disable' => true
    )
  end
  notifies :restart, 'hashicorp_vault_service[vault]', :delayed
end

hashicorp_vault_config_storage 'Raft storage' do
  owner node['vault']['user']
  group node['vault']['group']
  type 'raft'
  options(
    'path' => node['vault']['dir']
  )

  notifies :restart, 'hashicorp_vault_service[vault]', :delayed
end

hashicorp_vault_service 'vault' do
  user node['vault']['user']
  group node['vault']['group']
  action %i(create enable start)
end


# Vault initialization, unseal, and user setup
if node['metadata']['vault']['initialize_vault'] == 'true'
  # Install curl for health checks
  package 'curl' do
    action :install
  end

  # Create keys directory
  directory '/apps/vault' do
    owner 'root'
    group 'root'
    mode '0755'
    recursive true
    action :create
  end

  # Initialize Vault
  bash 'initialize_vault' do
    live_stream true
    code <<-EOH
      set -x 
      # Wait for Vault service to be ready
      export VAULT_ADDR=#{configure_ssl ? "https://#{node['fqdn']}:#{port}" : "http://#{node['fqdn']}:#{port}"}
      #{configure_ssl ? "export VAULT_CACERT=#{node['vault']['certs_dir']}/rootCA.crt" : ''}
      
      for i in {1..30}; do
        if vault status 2>&1 | grep -q "Initialized.*false"; then
          echo "Vault service is ready for initialization"
          break
        fi
        echo "Waiting for Vault service to start... (attempt $i/30)"
        sleep 5
      done
      
      vault operator init > /apps/vault/keys
      sleep 15
    EOH
      user 'root'
    subscribes :run, 'hashicorp_vault_service[vault]', :delayed
    not_if { ::File.exist?('/apps/vault/keys') }
    sensitive true
  end

  # Extract root token and unseal vault
  bash 'unseal_vault' do
    live_stream true
    code <<-EOH
      export VAULT_ADDR=#{configure_ssl ? "https://#{node['fqdn']}:#{port}" : "http://#{node['fqdn']}:#{port}"}
      #{configure_ssl ? "export VAULT_CACERT=#{node['vault']['certs_dir']}/rootCA.crt" : ''}
      
      # Extract unseal keys and unseal vault
      grep "^Unseal Key" /apps/vault/keys | awk -F': ' '{print $2}' | while read key; do
        vault operator unseal "$key"
      done
      touch /apps/vault/.init_unsealed
    EOH
    user 'root'
    subscribes :run, 'bash[initialize_vault]', :delayed
    only_if { ::File.exist?('/apps/vault/keys') }
    not_if { ::File.exist?('/apps/vault/.init_unsealed') }
    sensitive true
  end

  # Login and configure vault
  bash 'configure_vault' do
    live_stream true
    code <<-EOH
      export VAULT_ADDR=#{configure_ssl ? "https://#{node['fqdn']}:#{port}" : "http://#{node['fqdn']}:#{port}"}
      #{configure_ssl ? "export VAULT_CACERT=#{node['vault']['certs_dir']}/rootCA.crt" : ''}
      
      # Extract root token and login
      export VAULT_TOKEN="$(cat /apps/vault/keys | grep Root | awk -F : {'print $2'} | cut -c2-)"
      echo "$VAULT_TOKEN" | vault login -
      
      # Enable auth methods and secrets engines
      vault auth enable userpass
      vault secrets enable transit
      
      # Create admin policy with broad permissions
      cat > /tmp/admin-policy.hcl << 'EOF'
# Full admin access to all paths
path "*" {
  capabilities = ["create", "read", "update", "delete", "list", "sudo"]
}
EOF
      
      vault policy write admin /tmp/admin-policy.hcl
      rm /tmp/admin-policy.hcl
      
      # Create admin user with admin policy
      vault write auth/userpass/users/#{node['metadata']['vault']['vault_user_name']} password=#{node['metadata']['vault']['vault_user_password']} policies=admin
      touch /apps/vault/.user_configured
    EOH
    subscribes :run, 'bash[unseal_vault]', :delayed
    only_if { ::File.exist?('/apps/vault/keys') }
    not_if { ::File.exist?('/apps/vault/.user_configured') }
    sensitive true
  end
end

template '/usr/local/bin/vault-unseal.sh' do
  source 'vault-unseal.sh.erb'
  owner 'root'
  group 'root'
  mode '0755'
  sensitive true
  variables(
    vault_addr: configure_ssl ? "https://#{node['fqdn']}:#{port}" : "http://#{node['fqdn']}:#{port}",
    vault_cacert: configure_ssl ? "#{node['vault']['certs_dir']}/rootCA.crt" : nil,
    keys_file: node['metadata']['vault']['initialize_vault'] == 'true' && node['metadata']['vault']['enable_autounseal'] == 'true' ? '/apps/vault/keys' : nil
  )
  action :create_if_missing
end

systemd_unit 'vault-unseal.service' do
  content({ 
    Unit: {
      Description: 'Vault Unseal',
      After: 'vault.service',
      Requires: 'vault.service',
      PartOf: 'vault.service',
    },
    Service: {
      Type: 'oneshot',
      User: 'root',
      ExecStartPre: '/bin/sleep 10',
      ExecStart: '/bin/sh -c \'/usr/local/bin/vault-unseal.sh\'',
      RemainAfterExit: false,
      StandardOutput: 'syslog',
      StandardError: 'syslog',
    },
    Install: {
      WantedBy: 'multi-user.target vault.service',
    } 
  })
  action [:create, :enable, :start]
end

service 'vault' do
  action :restart
end

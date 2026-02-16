port = node['metadata']['openbao']['port']
domain = "openbao.#{node['metadata']['openbao']['domain']}"
use_ssl = node['metadata']['openbao']['configure_ssl'] == 'true'
vault_addr = "#{use_ssl ? 'https' : 'http'}://#{node['fqdn']}:#{port}"
ca_cert = use_ssl ? "#{node['openbao']['certs_dir']}/CAs/public.crt" : ""
admin_username = node['metadata']['openbao']['openbao_user_name']
admin_password = node['metadata']['openbao']['openbao_user_password']

if node['metadata']['openbao']['add_data_volume'] == 'true'
  mount_path node['openbao']['data_dir'] do
    device node['openbao']['data_device_name']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['openbao']['user']
    group node['openbao']['group']
    action :mount
  end
else
  directory node['openbao']['data_dir'] do
    owner node['openbao']['user']
    group node['openbao']['group']
    mode '0700'
    action :create
    recursive true
  end
end

directory node['openbao']['data_dir'] do
  owner node['openbao']['user']
  group node['openbao']['group']
  mode '0750'
  action :create
  recursive true
end

file node['openbao']['log_file'] do
  owner node['openbao']['user']
  group node['openbao']['group']
  mode '0644'
  action :create_if_missing
end

execute 'add openbao host entry' do
  command "echo '#{node['ipaddress']} #{domain}' >> /etc/hosts"
  not_if "grep -q '#{domain}' /etc/hosts"
end

if use_ssl
  openbao_certs node['openbao']['conf_dir'] do
    certs_dir node['openbao']['certs_dir']
    server_common_name 'OpenBao Server Certificate'
    client_common_name 'OpenBao Client Certificate'
    owner node['openbao']['user']
    group node['openbao']['group']
    ca_common_name 'OpenBao Root CA'
    domain domain
    san_dns ['localhost', node['fqdn'], domain]
    sensitive true
    action [:create, :combine]
    not_if { ::File.exist?("#{node['openbao']['certs_dir']}/openbao.pem") && ::File.exist?("#{node['openbao']['certs_dir']}/CAs/public.crt") }
  end
end

template "#{node['openbao']['conf_dir']}openbao/openbao.hcl" do
  source 'openbao.hcl.erb'
  owner node['openbao']['user']
  group node['openbao']['group']
  mode '0640'
  variables(
    bind_address: "#{node['openbao']['bind']}",
    port: port,
    log_file: "#{node['openbao']['log_file']}", 
    work_dir: node['openbao']['data_dir'],
    tls_mode: use_ssl ? false : true ,
    require_client_cert: false, # use_ssl ? true : false
    tls_cert_file: use_ssl ? "#{node['openbao']['certs_dir']}/openbao.pem" : nil,
    tls_key_file: use_ssl ? "#{node['openbao']['certs_dir']}/server/server.key" : nil 
  )
  # sensitive true
  notifies :restart, "service[#{node['openbao']['service_name']}]", :delayed
end

if node['metadata']['openbao']['initialize_openbao'] == 'true'
  # Create keys directory
  directory '/apps/openbao' do
    owner 'root'
    group 'root'
    mode '0755'
    recursive true
    action :create
  end

  # Initialize openbao
  bash 'initialize_openbao' do
    live_stream true
    code <<-EOH
      set -x 
      # Wait for openbao service to be ready
      export VAULT_ADDR=#{vault_addr}
      #{use_ssl ? "export VAULT_CACERT=#{ca_cert}" : ""}
      
      for i in {1..30}; do
        if bao status 2>&1 | grep -q "Initialized.*false"; then
          echo "openbao service is ready for initialization"
          break
        fi
        echo "Waiting for openbao service to start... (attempt $i/30)"
        sleep 10
      done
      
      bao operator init > /apps/openbao/keys
      sleep 15
    EOH
    user 'root'
    not_if { ::File.exist?('/apps/openbao/keys') }
    # sensitive true
  end

  template '/usr/local/openbao-unseal.sh' do
    source 'openbao_unseal.sh.erb'
    owner 'root'
    group 'root'
    mode '0755'
    sensitive true
    variables(
      openbao_addr: vault_addr,
      openbao_cacert: use_ssl ? ca_cert : "",
      keys_file: node['metadata']['openbao']['initialize_openbao'] == 'true' && node['metadata']['openbao']['enable_autounseal'] == 'true' ? '/apps/openbao/keys' : nil
    )
    action :create
    notifies :start, "systemd_unit[#{node['openbao']['service_name']}-unseal.service]", :immediately
  end

  systemd_unit 'openbao-unseal.service' do
    content({ 
      Unit: {
        Description: 'OpenBao Unseal',
        After: 'openbao.service',
        Requires: 'openbao.service',
        PartOf: 'openbao.service',
      },
      Service: {
        Type: 'oneshot',
        User: 'root',
        ExecStartPre: '/bin/sleep 10',
        ExecStart: '/bin/sh -c \'/usr/local/openbao-unseal.sh\'',
        RemainAfterExit: false,
        StandardOutput: 'syslog',
        StandardError: 'syslog',
      },
      Install: {
        WantedBy: 'multi-user.target openbao.service',
      } 
    })
    action [:create, :enable, :start]
    notifies :restart, "service[#{node['openbao']['service_name']}]", :delayed
  end

  service node['openbao']['service_name'] do
    action :nothing
  end

  # Login and configure openbao
  bash 'configure_openbao' do
    live_stream true
    code <<-EOH
      export VAULT_ADDR=#{vault_addr}
      #{use_ssl ? "export VAULT_CACERT=#{ca_cert}" : ""}
      
      # Extract root token and login
      export VAULT_TOKEN="$(cat /apps/openbao/keys | grep Root | awk -F : {'print $2'} | cut -c2-)"
      echo "$VAULT_TOKEN" | bao login -
      
      # Enable auth methods and secrets engines
      bao auth enable userpass
      bao secrets enable transit
      
      # Create admin policy with broad permissions
      cat > /tmp/admin-policy.hcl << 'EOF'
# Full admin access to all paths
path "*" {
  capabilities = ["create", "read", "update", "delete", "list", "sudo"]
}
EOF
      
      bao policy write admin /tmp/admin-policy.hcl
      rm /tmp/admin-policy.hcl
      
      # Create admin user with admin policy
      bao write auth/userpass/users/#{admin_username} password=#{admin_password} policies=admin
      touch /apps/openbao/.user_configured
    EOH
    subscribes :run, "service#{[node['openbao']['service_name']]}", :delayed
    only_if { ::File.exist?('/apps/openbao/keys') }
    not_if { ::File.exist?('/apps/openbao/.user_configured') }
    # sensitive true
  end
end





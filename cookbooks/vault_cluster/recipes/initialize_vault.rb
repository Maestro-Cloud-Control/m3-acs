configure_ssl = node['metadata']['vault_cluster']['configure_ssl'] == 'true'
port = node['metadata']['vault_cluster']['api_port']
tokens_dir = node['vault_cluster']['config_dir'] + '/tokens'
tls_option = configure_ssl ? "--tls-skip-verify" : ""
domain = node['metadata']['vault_cluster']['domain']
hostname = node['metadata']['vault_cluster']['hostname']
vault_dns = "#{hostname}.#{domain}"
configure_pki = node['metadata']['vault_cluster']['configure_pki'] == 'true'
domain_pki = node['metadata']['vault_cluster']['domain_pki']

directory tokens_dir do
  owner node['vault_cluster']['user']
  group node['vault_cluster']['group']
  mode '0750'
  action :create
  recursive true
end

bash 'Initialize Vault' do
  live_stream true
  code <<-EOH
    set -x 
    # Wait for Vault service to be ready - use localhost for local connection
    export VAULT_ADDR=#{configure_ssl ? "https://127.0.0.1:#{port}" : "http://127.0.0.1:#{port}"}
    
    for i in {1..30}; do
      if vault status #{tls_option} 2>&1 | grep -q "Initialized.*false"; then
        echo "Vault service is ready for initialization"
        break
      fi
      echo "Waiting for Vault service to start... (attempt $i/30)"
      sleep 5
    done
    
    vault operator init #{tls_option} > #{tokens_dir}/keys
    sleep 15
  EOH
  user 'root'
  not_if { ::File.exist?("#{tokens_dir}/keys") }
  # sensitive true
  live_stream true
end

# Extract root token and unseal vault
bash 'Unseal Vault' do
  live_stream true
  code <<-EOH
    export VAULT_ADDR=#{configure_ssl ? "https://127.0.0.1:#{port}" : "http://127.0.0.1:#{port}"}
    
    # Extract unseal keys and unseal vault
    grep "^Unseal Key" #{tokens_dir}/keys | awk -F': ' '{print $2}' | while read key; do
      vault operator unseal #{tls_option} "$key" 
    done
    touch #{tokens_dir}/.init_unsealed
  EOH
  user 'root'
  only_if { ::File.exist?("#{tokens_dir}/keys") }
  not_if { ::File.exist?("#{tokens_dir}/.init_unsealed") }
  live_stream true
end



# Login and configure vault
bash 'Configure Vault' do
  live_stream true
  code <<-EOH
    export VAULT_ADDR=#{configure_ssl ? "https://127.0.0.1:#{port}" : "http://127.0.0.1:#{port}"}
    
    # Extract root token and login
    export VAULT_TOKEN="$(cat #{tokens_dir}/keys | grep Root | awk -F : {'print $2'} | cut -c2-)"
    echo "$VAULT_TOKEN" | vault login #{tls_option} -
    
    # Enable auth methods and secrets engines
    vault auth enable #{tls_option} userpass
    vault secrets enable #{tls_option} transit
    
    # Create admin policy with broad permissions
    cat > /tmp/admin-policy.hcl << 'EOF'
# Full admin access to all paths
path "*" {
  capabilities = ["create", "read", "update", "delete", "list", "sudo"]
}
EOF

    cat > /tmp/cluster-node-policy.hcl << 'EOF'
path "sys/*" {
  capabilities = ["read"]
}

path "pki/*" {
  capabilities = ["create", "read", "update", "list"]
}
EOF

    vault policy write #{tls_option} admin-policy /tmp/admin-policy.hcl 
    rm /tmp/admin-policy.hcl

    vault policy write #{tls_option} cluster-node-policy /tmp/cluster-node-policy.hcl
    rm /tmp/cluster-node-policy.hcl
    
    # Create admin user with admin policy
    vault write #{tls_option} auth/userpass/users/#{node['metadata']['vault_cluster']['vault_username']} password=#{node['metadata']['vault_cluster']['vault_user_password']} policies=admin-policy

    # Create cluster node token with cluster-node-policy
    vault token create #{tls_option} -policy="cluster-node-policy" --format=json > #{tokens_dir}/cluster_node_token.json
    cat #{tokens_dir}/cluster_node_token.json | grep 'client_token' | awk -F '"' '{print $4}' > #{tokens_dir}/cluster_node_token

    touch #{tokens_dir}/.user_configured
  EOH
  only_if { ::File.exist?("#{tokens_dir}/keys") }
  not_if { ::File.exist?("#{tokens_dir}/.user_configured") }
  sensitive false
  live_stream true
end

ruby_block 'Store certificates in node attributes' do
  block do
    node.normal['shared']['keys'] = ::File.read("#{tokens_dir}/keys")
    node.normal['shared']['cluster_node_token'] = ::File.read("#{tokens_dir}/cluster_node_token").strip
    node.normal['shared']['vault_ready'] = 'true'
    node.save
  end
end

if configure_pki
  package 'jq'

  directory "#{node['vault_cluster']['certs_dir']}/pki" do
    owner node['vault_cluster']['user']
    group node['vault_cluster']['group']
    mode '0750'
    action :create
    recursive true
  end

  bash 'Configure Vault PKI' do
    cwd "#{node['vault_cluster']['certs_dir']}/pki"
    code <<-EOH
      export VAULT_ADDR=#{configure_ssl ? "https://127.0.0.1:#{port}" : "http://127.0.0.1:#{port}"}
      
      # Extract root token and login
      export VAULT_TOKEN="$(cat #{tokens_dir}/keys | grep Root | awk -F : {'print $2'} | cut -c2-)"
      echo "$VAULT_TOKEN" | vault login #{tls_option} -
      
      # Enable KV v2 secrets engine for Let's Encrypt certificates
      vault secrets enable #{tls_option} -path=external-certs -version=2 kv

      # Enable PKI secrets engine at pki path
      vault secrets enable #{tls_option} -path=pki pki
      
      # Set max lease TTL to 10 years (87600 hours)
      vault secrets tune #{tls_option} -max-lease-ttl=87600h pki

      # Generate root CA certificate
      vault write #{tls_option} -format=json pki/root/generate/internal \
        common_name="Root CA #{domain_pki}" \
        ttl=87600h | jq -r '.data.certificate' > root_ca.crt.pem

      vault write #{tls_option} pki/config/urls \
        issuing_certificates="$VAULT_ADDR/v1/pki/ca" \
        crl_distribution_points="$VAULT_ADDR/v1/pki/crl"
      
      # Enable intermediate PKI at pki_int path
      vault secrets enable #{tls_option} -path=pki_int pki
      
      # Set max lease TTL to 3 years (26280 hours)
      vault secrets tune #{tls_option} -max-lease-ttl=26280h pki_int

      # Generate intermediate CA CSR
      vault write #{tls_option} -format=json pki_int/intermediate/generate/internal \
        common_name="Intermediate CA" \
        ttl=26280h | jq -r '.data.csr' > pki_intermediate.csr

      # Sign intermediate certificate with root CA
      vault write #{tls_option} -format=json pki/root/sign-intermediate \
        csr=@pki_intermediate.csr \
        format=pem_bundle \
        ttl=26280h | jq -r '.data.certificate' > intermediate.crt.pem

      # Import signed intermediate certificate
      vault write #{tls_option} pki_int/intermediate/set-signed certificate=@intermediate.crt.pem

      # Set default issuer for pki_int (required for Vault 1.11+)
      ISSUER_ID=$(vault read #{tls_option} -format=json pki_int/config/issuers | jq -r '.data.default')
      if [ "$ISSUER_ID" = "null" ] || [ -z "$ISSUER_ID" ]; then
        ISSUER_ID=$(vault list #{tls_option} -format=json pki_int/issuers | jq -r '.[]' | head -1)
        vault write #{tls_option} pki_int/config/issuers default="$ISSUER_ID"
      fi

      vault write #{tls_option} pki_int/config/urls \
        issuing_certificates="$VAULT_ADDR/v1/pki_int/ca" \
        crl_distribution_points="$VAULT_ADDR/v1/pki_int/crl"

      vault write #{tls_option} pki_int/roles/subdomain-role \
        allowed_domains="#{domain_pki}" \
        allow_subdomains=true \
        allow_bare_domains=true \
        allow_glob_domains=false \
        max_ttl=8760h \
        ttl=8760h \
        key_type="rsa" \
        key_bits=2048 \
        generate_lease=true

      vault write #{tls_option} pki_int/roles/mtls-role \
        allow_any_name=true \
        allow_subdomains=true \
        allow_bare_domains=true \
        allow_glob_domains=false \
        require_cn=false \
        allow_ip_sans=true \
        max_ttl=8760h \
        ttl=8760h \
        key_type="rsa" \
        key_bits=2048 \
        generate_lease=true \
        server_flag=true \
        client_flag=true

      # Create admin policy with broad permissions
      cat > pki-issue.hcl << 'EOF'
path "pki_int/issue/mtls-role" {
  capabilities = ["create", "update"]
}

path "pki_int/issue/subdomain-role" {
  capabilities = ["create", "update"]
}

# Optionally, allow reading the CA chain and CRL if needed
path "pki_int/cert/ca" {
  capabilities = ["read"]
}
path "pki_int/cert/crl" {
  capabilities = ["read"]
}

# Allow read access to Let's Encrypt certificates stored in KV v2 engine
path "external-certs/data/*" {
  capabilities = ["read", "list"]
}
path "external-certs/metadata/*" {
  capabilities = ["read", "list"]
}
EOF

      vault policy write #{tls_option} pki-issue pki-issue.hcl

      touch .pki_configured
    EOH
    sensitive false
    live_stream true
    not_if { ::File.exist?("#{node['vault_cluster']['certs_dir']}/pki/.pki_configured") }
  end
end

template '/usr/local/bin/vault-unseal.sh' do
  source 'vault-unseal.sh.erb'
  owner 'root'
  group 'root'
  mode '0755'
  sensitive true
  variables(
    port: port,
    keys_file: "#{tokens_dir}/keys",
    tls_option: tls_option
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

# Rotate PKI issue token on every Chef run (runs after initial PKI setup)
bash 'Rotate PKI issue token' do
  cwd "#{node['vault_cluster']['certs_dir']}/pki"
  code <<-EOH
    export VAULT_ADDR=#{configure_ssl ? "https://#{vault_dns}:#{port}" : "http://#{vault_dns}:#{port}"}
    ROOT_TOKEN=$(grep 'Initial Root Token' #{tokens_dir}/keys | awk -F': ' '{print $2}')
    vault login #{tls_option} $ROOT_TOKEN
    vault token revoke #{tls_option} "#{node['vault_pki']['token']}" || true
    vault token create #{tls_option} -policy="pki-issue" -orphan -ttl=8760h -renewable=true -display-name="pki-issue-service" --format=json > pki_issue_token.json
    cat pki_issue_token.json | jq -r '.auth.client_token' > pki_issue_token
  EOH
  sensitive true
  live_stream false
  only_if { configure_pki && ::File.exist?("#{node['vault_cluster']['certs_dir']}/pki/.pki_configured") }
end

ruby_block 'Store PKI token in node attributes' do
  block do
    if configure_pki
      pki_issue_token_file = "#{node['vault_cluster']['certs_dir']}/pki/pki_issue_token"
      if ::File.exist?(pki_issue_token_file)
        Chef::Log.info("Storing Vault PKI issue token in node attributes")
        node.normal['vault_pki']['vault_service_name'] = node['metadata']['vault_cluster']['vault_service_name']
        node.normal['vault_pki']['token'] = ::File.read(pki_issue_token_file).strip
        pki_dns = configure_pki ? "vault.#{domain}" : vault_dns
        node.normal['vault_pki']['url'] = configure_ssl ? "https://#{pki_dns}:#{port}" : "http://#{pki_dns}:#{port}"
        node.save
      end
    end
  end
  only_if { configure_pki }
end

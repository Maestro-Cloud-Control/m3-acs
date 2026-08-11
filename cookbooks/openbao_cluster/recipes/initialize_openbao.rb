configure_ssl = node['metadata']['openbao_cluster']['configure_ssl'] == 'true'
port = node['metadata']['openbao_cluster']['api_port']
tokens_dir = node['openbao_cluster']['config_dir'] + '/tokens'
tls_option = configure_ssl ? "--tls-skip-verify" : ""
domain = node['metadata']['openbao_cluster']['domain']
hostname = node['metadata']['openbao_cluster']['hostname']
configure_pki = node['metadata']['openbao_cluster']['configure_pki'] == 'true'
domain_pki = node['metadata']['openbao_cluster']['domain_pki']
configure_haproxy = node['metadata']['openbao_cluster']['setup_haproxy'] == 'true'
normalized_hostname = configure_haproxy ? hostname.to_s.sub(/\d+\z/, '') : hostname.to_s
openbao_dns = "#{normalized_hostname}.#{domain}"

directory tokens_dir do
  owner node['openbao_cluster']['user']
  group node['openbao_cluster']['group']
  mode '0750'
  action :create
  recursive true
end

bash 'Initialize openbao' do
  live_stream true
  code <<-EOH
    set -x 
    # Wait for openbao service to be ready - use localhost for local connection
    export VAULT_ADDR=#{configure_ssl ? "https://127.0.0.1:#{port}" : "http://127.0.0.1:#{port}"}
    
    for i in {1..30}; do
      if bao status #{tls_option} 2>&1 | grep -q "Initialized.*false"; then
        echo "openbao service is ready for initialization"
        break
      fi
      echo "Waiting for openbao service to start... (attempt $i/30)"
      sleep 5
    done
    
    bao operator init #{tls_option} > #{tokens_dir}/keys
    sleep 15
  EOH
  user 'root'
  not_if { ::File.exist?("#{tokens_dir}/keys") }
  # sensitive true
  live_stream true
end

# Extract root token and unseal openbao
bash 'Unseal openbao' do
  live_stream true
  code <<-EOH
    export VAULT_ADDR=#{configure_ssl ? "https://127.0.0.1:#{port}" : "http://127.0.0.1:#{port}"}
    
    # Extract unseal keys and unseal openbao
    grep "^Unseal Key" #{tokens_dir}/keys | awk -F': ' '{print $2}' | while read key; do
      bao operator unseal #{tls_option} "$key" 
    done
    touch #{tokens_dir}/.init_unsealed
  EOH
  user 'root'
  only_if { ::File.exist?("#{tokens_dir}/keys") }
  not_if { ::File.exist?("#{tokens_dir}/.init_unsealed") }
  live_stream true
end



# Login and configure openbao
bash 'Configure openbao' do
  live_stream true
  code <<-EOH
    export VAULT_ADDR=#{configure_ssl ? "https://127.0.0.1:#{port}" : "http://127.0.0.1:#{port}"}
    
    # Extract root token and login
    export VAULT_TOKEN="$(cat #{tokens_dir}/keys | grep Root | awk -F : {'print $2'} | cut -c2-)"
    echo "$VAULT_TOKEN" | bao login #{tls_option} -
    
    # Enable auth methods and secrets engines
    bao auth enable #{tls_option} userpass
    bao secrets enable #{tls_option} transit
    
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

    bao policy write #{tls_option} admin-policy /tmp/admin-policy.hcl 
    rm /tmp/admin-policy.hcl

    bao policy write #{tls_option} cluster-node-policy /tmp/cluster-node-policy.hcl
    rm /tmp/cluster-node-policy.hcl
    
    # Create admin user with admin policy
    bao write #{tls_option} auth/userpass/users/#{node['metadata']['openbao_cluster']['openbao_user_name'] || node['metadata']['openbao_cluster']['openbao_username']} password=#{node['metadata']['openbao_cluster']['openbao_user_password']} policies=admin-policy

    # Create cluster node token with cluster-node-policy
    bao token create #{tls_option} -policy="cluster-node-policy" --format=json > #{tokens_dir}/cluster_node_token.json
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
    node.normal['shared']['openbao_ready'] = 'true'
    node.save
  end
end

if configure_pki
  package 'jq'

  directory "#{node['openbao_cluster']['certs_dir']}/pki" do
    owner node['openbao_cluster']['user']
    group node['openbao_cluster']['group']
    mode '0750'
    action :create
    recursive true
  end

  bash 'Configure openbao PKI' do
    cwd "#{node['openbao_cluster']['certs_dir']}/pki"
    code <<-EOH
      export VAULT_ADDR=#{configure_ssl ? "https://#{openbao_dns}:#{port}" : "http://#{openbao_dns}:#{port}"}
      
      # Extract root token and login
      export VAULT_TOKEN="$(cat #{tokens_dir}/keys | grep Root | awk -F : {'print $2'} | cut -c2-)"
      echo "$VAULT_TOKEN" | bao login #{tls_option} -
      
      # Enable KV v2 secrets engine for Let's Encrypt certificates
      bao secrets enable #{tls_option} -path=external-certs -version=2 kv

      # Enable PKI secrets engine at pki path
      bao secrets enable #{tls_option} -max-lease-ttl=87600h -path=pki pki

      # Generate root CA certificate
      bao write #{tls_option} -format=json pki/root/generate/internal \
        common_name="Root CA #{domain_pki}" \
        ttl=87600h | jq -r '.data.certificate' > root_ca.crt.pem

      bao write #{tls_option} pki/config/urls \
        issuing_certificates="$VAULT_ADDR/v1/pki/ca" \
        crl_distribution_points="$VAULT_ADDR/v1/pki/crl"
      
      # Enable intermediate PKI at pki_int path
      bao secrets enable #{tls_option} -max-lease-ttl=26280h -path=pki_int pki
      
      # Generate intermediate CA CSR
      bao write #{tls_option} -format=json pki_int/intermediate/generate/internal \
        common_name="Intermediate CA" \
        ttl=26280h | jq -r '.data.csr' > pki_intermediate.csr

      # Sign intermediate certificate with root CA
      bao write #{tls_option} -format=json pki/root/sign-intermediate \
        csr=@pki_intermediate.csr \
        format=pem_bundle \
        ttl=26280h | jq -r '.data.certificate' > intermediate.crt.pem

      # Import signed intermediate certificate
      bao write #{tls_option} pki_int/intermediate/set-signed certificate=@intermediate.crt.pem

      # Set default issuer for pki_int (required for openbao 1.11+)
      ISSUER_ID=$(bao read #{tls_option} -format=json pki_int/config/issuers | jq -r '.data.default')
      if [ "$ISSUER_ID" = "null" ] || [ -z "$ISSUER_ID" ]; then
        ISSUER_ID=$(bao list #{tls_option} -format=json pki_int/issuers | jq -r '.[]' | head -1)
        bao write #{tls_option} pki_int/config/issuers default="$ISSUER_ID"
      fi

      bao write #{tls_option} pki_int/config/urls \
        issuing_certificates="$VAULT_ADDR/v1/pki_int/ca" \
        crl_distribution_points="$VAULT_ADDR/v1/pki_int/crl"

      bao write #{tls_option} pki_int/roles/subdomain-role \
        allowed_domains="#{domain_pki}" \
        allow_subdomains=true \
        allow_bare_domains=true \
        allow_glob_domains=false \
        max_ttl=8760h \
        ttl=8760h \
        key_type="rsa" \
        key_bits=2048 \
        generate_lease=true

      bao write #{tls_option} pki_int/roles/mtls-role \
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

      bao policy write #{tls_option} pki-issue pki-issue.hcl

      touch .pki_configured
    EOH
    sensitive false
    live_stream true
    not_if { ::File.exist?("#{node['openbao_cluster']['certs_dir']}/pki/.pki_configured") }
  end
end

template '/usr/local/bin/openbao-unseal.sh' do
  source 'openbao-unseal.sh.erb'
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

systemd_unit 'openbao-unseal.service' do
  content({ 
    Unit: {
      Description: 'openbao Unseal',
      After: 'openbao.service',
      Requires: 'openbao.service',
      PartOf: 'openbao.service',
    },
    Service: {
      Type: 'oneshot',
      User: 'root',
      ExecStartPre: '/bin/sleep 10',
      ExecStart: '/bin/sh -c \'/usr/local/bin/openbao-unseal.sh\'',
      RemainAfterExit: false,
      StandardOutput: 'syslog',
      StandardError: 'syslog',
    },
    Install: {
      WantedBy: 'multi-user.target openbao.service',
    } 
  })
  action [:create, :enable, :start]
end

# Rotate PKI issue token on every Chef run (runs after initial PKI setup)
bash 'Rotate PKI issue token' do
  cwd "#{node['openbao_cluster']['certs_dir']}/pki"
  code <<-EOH
    export VAULT_ADDR=#{configure_ssl ? "https://#{openbao_dns}:#{port}" : "http://#{openbao_dns}:#{port}"}
    ROOT_TOKEN=$(grep 'Initial Root Token' #{tokens_dir}/keys | awk -F': ' '{print $2}')
    bao login #{tls_option} $ROOT_TOKEN
    bao token revoke #{tls_option} "#{node['vault_pki']['token']}" || true
    bao token create #{tls_option} -policy="pki-issue" -orphan -ttl=8760h -renewable=true -display-name="pki-issue-service" --format=json > pki_issue_token.json
    cat pki_issue_token.json | jq -r '.auth.client_token' > pki_issue_token
  EOH
  sensitive true
  live_stream false
  only_if { configure_pki && ::File.exist?("#{node['openbao_cluster']['certs_dir']}/pki/.pki_configured") }
end

ruby_block 'Store PKI token in node attributes' do
  block do
    if configure_pki
      pki_issue_token_file = "#{node['openbao_cluster']['certs_dir']}/pki/pki_issue_token"
      if ::File.exist?(pki_issue_token_file)
        Chef::Log.info("Storing openbao PKI issue token in node attributes")
        node.normal['vault_pki']['vault_service_name'] = node['metadata']['openbao_cluster']['vault_service_name']
        node.normal['vault_pki']['token'] = ::File.read(pki_issue_token_file).strip
        node.normal['vault_pki']['url'] = configure_ssl ? "https://#{openbao_dns}:#{port}" : "http://#{openbao_dns}:#{port}"
        node.save
      end
    end
  end
  only_if { configure_pki }
end

# Append retry_join block for raft connection to leader (node1) inside storage block
leader_dns = "vault1.#{node['metadata']['vault_cluster_pki']['domain']}"
config_path = File.join(node['vault_cluster_pki']['config_dir'], 'config.hcl')
scheme = node['metadata']['vault_cluster_pki']['configure_ssl'] == 'true' ? 'https' : 'http'
certs_dir = node['vault_cluster_pki']['certs_dir']
configure_ssl = node['metadata']['vault_cluster_pki']['configure_ssl'] == 'true'
port = node['metadata']['vault_cluster_pki']['api_port']
unique_id = node['metadata']['vault_cluster_pki']['unique_id']
tokens_dir = node['vault_cluster_pki']['config_dir'] + '/tokens'
tls_option = configure_ssl ? "--tls-skip-verify" : ""
domain = node['metadata']['vault_cluster_pki']['domain']
vault_dns = "vault#{node['metadata']['vault_cluster_pki']['node_id']}.#{domain}"

directory tokens_dir do
  owner node['vault_cluster_pki']['user']
  group node['vault_cluster_pki']['group']
  mode '0750'
  action :create
  recursive true
end

ruby_block 'Wait for Vault initialization on the first node...' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    tries = 0
    vault_ready = nil
    until vault_ready == 'true' || tries >= 30
      search_result = query.search(:node, "roles:vault_cluster_pki AND metadata_vault_cluster_pki_unique_id:#{unique_id} AND shared_vault_ready:true AND metadata_vault_cluster_pki_node_id:1")
      unless search_result.first.empty?
        vault_ready = search_result.first.first['shared']['vault_ready']
      end
      Chef::Log.info("Waiting for Vault initialization on the first node... #{vault_ready}")
      sleep 10
      tries += 1
    end

    if vault_ready != 'true'
      raise 'Vault initialization on the first node timed out.'
    end
    
    Chef::Log.info("SSL certificate generation completed. Retrieving certificates from the first node...")
    node.normal['shared']['keys'] = search_result.first.first['shared']['keys']
    node.save
  end
  action :run
end

file "#{tokens_dir}/keys" do
  content lazy { node['shared']['keys'] }
  owner node['vault_cluster_pki']['user']
  group node['vault_cluster_pki']['group']
  mode '0644'
  action :create
end

ruby_block 'append raft retry_join block inside storage' do
  block do
    content = File.read(config_path)
    storage_block_match = content.match(/storage\s+"raft"\s*{[\s\S]*?}/)
    if storage_block_match && !storage_block_match[0].include?('retry_join') && node['metadata']['vault_cluster_pki']['node_id'] != '1'
      retry_join = "\n  retry_join {\n    leader_api_addr = \"#{scheme}://#{leader_dns}:#{node['metadata']['vault_cluster_pki']['api_port']}\"\n"
      if scheme == 'https'
        retry_join << "    leader_ca_cert_file = \"#{certs_dir}/CAs/public.crt\"\n"
        retry_join << "    leader_client_cert_file = \"#{certs_dir}/public.crt\"\n"
        retry_join << "    leader_client_key_file = \"#{certs_dir}/private.key\"\n"
      end
      retry_join << "  }\n"
      new_storage_block = storage_block_match[0].sub(/}\s*$/, "#{retry_join}}")
      new_content = content.sub(storage_block_match[0], new_storage_block)
      File.open(config_path, 'w') { |f| f.write(new_content) }
    end
  end
  action :run
end

service 'vault' do
  action :restart
end


bash 'Check Vault readiness' do
  live_stream true
  code <<-EOH
    set -x 
    # Wait for Vault service to be ready
    export VAULT_ADDR=#{configure_ssl ? "https://#{vault_dns}:#{port}" : "http://#{vault_dns}:#{port}"}
    
    for i in {1..30}; do
        if vault status #{tls_option} 2>&1 | grep -q "Initialized.*false"; then
        echo "Vault service is ready for initialization"
          break
        fi
      echo "Waiting for Vault service to start... (attempt $i/30)"
      sleep 5
    done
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
    export VAULT_ADDR=#{configure_ssl ? "https://#{vault_dns}:#{port}" : "http://#{vault_dns}:#{port}"}
    
    # Extract unseal keys and unseal vault
    grep "^Unseal Key" #{tokens_dir}/keys | awk -F': ' '{print $2}' | while read key; do
      /usr/local/bin/vault operator unseal #{tls_option} "$key" 
    done
  EOH
  user 'root'
  only_if { ::File.exist?("#{tokens_dir}/keys") }
  live_stream true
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

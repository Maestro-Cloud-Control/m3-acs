# Append retry_join block for raft connection to leader (node1) inside storage block
leader_dns = "openbao1.#{node['metadata']['openbao_cluster']['domain']}"
config_path = File.join(node['openbao_cluster']['config_dir'], 'config.hcl')
scheme = node['metadata']['openbao_cluster']['configure_ssl'] == 'true' ? 'https' : 'http'
certs_dir = node['openbao_cluster']['certs_dir']
configure_ssl = node['metadata']['openbao_cluster']['configure_ssl'] == 'true'
port = node['metadata']['openbao_cluster']['api_port']
unique_id = node['metadata']['openbao_cluster']['unique_id']
tokens_dir = node['openbao_cluster']['config_dir'] + '/tokens'
tls_option = configure_ssl ? "--tls-skip-verify" : ""

directory tokens_dir do
  owner node['openbao_cluster']['user']
  group node['openbao_cluster']['group']
  mode '0750'
  action :create
  recursive true
end

ruby_block 'Wait for openbao initialization on the first node...' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    tries = 0
    openbao_ready = nil
    until openbao_ready == 'true' || tries >= 30
      search_result = query.search(:node, "roles:openbao_cluster AND metadata_openbao_cluster_unique_id:#{unique_id} AND shared_openbao_ready:true AND metadata_openbao_cluster_node_id:1")
      unless search_result.first.empty?
        openbao_ready = search_result.first.first['shared']['openbao_ready']
      end
      Chef::Log.info("Waiting for openbao initialization on the first node... #{openbao_ready}")
      sleep 10
      tries += 1
    end

    if openbao_ready != 'true'
      raise 'openbao initialization on the first node timed out.'
    end
    
    Chef::Log.info("SSL certificate generation completed. Retrieving certificates from the first node...")
    node.normal['shared']['keys'] = search_result.first.first['shared']['keys']
    node.save
  end
  action :run
end

file "#{tokens_dir}/keys" do
  content lazy { node['shared']['keys'] }
  owner node['openbao_cluster']['user']
  group node['openbao_cluster']['group']
  mode '0644'
  action :create
end

ruby_block 'append raft retry_join block inside storage' do
  block do
    node.run_state['openbao_restart_required'] = false
    content = File.read(config_path)
    storage_block_match = content.match(/storage\s+"raft"\s*{[\s\S]*?}/)
    if storage_block_match && !storage_block_match[0].include?('retry_join') && node['metadata']['openbao_cluster']['node_id'] != '1'
      retry_join = "\n  retry_join {\n    leader_api_addr = \"#{scheme}://#{leader_dns}:#{node['metadata']['openbao_cluster']['api_port']}\"\n"
      if scheme == 'https'
        retry_join << "    leader_ca_cert_file = \"#{certs_dir}/CAs/public.crt\"\n"
        retry_join << "    leader_client_cert_file = \"#{certs_dir}/public.crt\"\n"
        retry_join << "    leader_client_key_file = \"#{certs_dir}/private.key\"\n"
      end
      retry_join << "  }\n"
      new_storage_block = storage_block_match[0].sub(/}\s*$/, "#{retry_join}}")
      new_content = content.sub(storage_block_match[0], new_storage_block)
      File.open(config_path, 'w') { |f| f.write(new_content) }
      node.run_state['openbao_restart_required'] = true
    end
  end
  action :run
end

service 'openbao' do
  action :restart
  only_if { node.run_state['openbao_restart_required'] }
end

# Wait for openbao service to start after restart
bash 'Wait for openbao service' do
  code <<-EOH
    export VAULT_ADDR=#{configure_ssl ? "https://127.0.0.1:#{port}" : "http://127.0.0.1:#{port}"}
    
    for i in {1..30}; do
      if bao status #{tls_option} 2>&1 | grep -qE "(Sealed|Initialized)"; then
        echo "openbao service is responding"
        exit 0
      fi
      echo "Waiting for openbao service to respond... (attempt $i/30)"
      sleep 5
    done
    echo "openbao service did not respond in time"
    exit 1
  EOH
  user 'root'
  only_if { node.run_state['openbao_restart_required'] }
end

# Note: Follower nodes in Raft don't need manual unsealing during initial join
# The openbao-unseal.service will handle automatic unsealing after the service starts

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

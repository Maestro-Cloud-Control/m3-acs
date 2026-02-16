#
# Cookbook:: minio
# Recipe:: install_kes
#
# Copyright:: 2023, The Authors, All Rights Reserved.

# Download KES binary
remote_file '/usr/local/bin/kes' do
  source node['minio']['kes_url']
  owner node['minio']['kes']['user']
  group node['minio']['kes']['group']
  mode '0755'
  action :create
end

# Generate KES server certificates
bash 'generate_kes_server_certs' do
  code <<~BASH
    /usr/local/bin/kes identity new \
      --key #{node['minio']['kes']['server_key_path']} \
      --cert #{node['minio']['kes']['server_crt_path']} \
      --ip "#{node['minio']['kes']['server_ip']}" \
      --dns #{node['minio']['kes']['server_dns']}
  BASH
  creates node['minio']['kes']['server_crt_path']
  notifies :restart, 'service[kes]', :delayed
end

# Generate MinIO KES client certificates and extract identity
bash 'generate_minio_kes_client_certs' do
  code <<~BASH
    # Generate client certificates
    /usr/local/bin/kes identity new \
      --key=#{node['minio']['kes_client']['key_path']} \
      --cert=#{node['minio']['kes_client']['crt_path']} \
      #{node['minio']['kes_client']['name']} > /tmp/minio-client-identity
    
    # Extract API key
    grep "API key:" /tmp/minio-client-identity -C 2 | tail -n1 | awk '{print $1}' > #{node['minio']['kes_client']['api_key_file_path']}
    
    # Extract identity and save to node file
    /usr/local/bin/kes identity of #{node['minio']['kes_client']['crt_path']} | tail -n 1 | awk '{print $1}' > /tmp/minio_identity.txt
    
    # Copy KES server cert for MinIO client
    cp #{node['minio']['kes']['server_crt_path']} #{node['minio']['kes_client']['server_tls_path']}
    
    # Set proper ownership for MinIO KES client files
    chown #{node['minio']['user']}:#{node['minio']['group']} #{node['minio']['kes_client']['key_path']}
    chown #{node['minio']['user']}:#{node['minio']['group']} #{node['minio']['kes_client']['crt_path']}
    chown #{node['minio']['user']}:#{node['minio']['group']} #{node['minio']['kes_client']['api_key_file_path']}
    chown #{node['minio']['user']}:#{node['minio']['group']} #{node['minio']['kes_client']['server_tls_path']}
    chown #{node['minio']['user']}:#{node['minio']['group']} -R #{node['minio']['kes_client']['dir']}
  BASH
  creates node['minio']['kes_client']['crt_path']
  notifies :restart, 'service[kes]', :delayed
end

# Read MinIO identity for KES config
ruby_block 'read_minio_identity' do
  block do
    if ::File.exist?('/tmp/minio_identity.txt')
      minio_identity = ::File.read('/tmp/minio_identity.txt').strip
      node.run_state['minio_identity'] = minio_identity
    end
  end
  action :run
end

if node['platform_family'] == 'rhel'
  execute 'Open ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=#{node['minio']['kes']['port']}/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end

# Create KES configuration
template node['minio']['kes']['server_config_path'] do
  source 'kes-config.yaml.erb'
  owner node['minio']['kes']['user']
  group node['minio']['kes']['group']
  mode '0600'
  variables(
    server_ip: node['minio']['kes']['server_ip'],
    port: node['minio']['kes']['port'],
    server_key_path: node['minio']['kes']['server_key_path'],
    server_crt_path: node['minio']['kes']['server_crt_path'],
    minio_identity: lazy { node.run_state['minio_identity'] },
    key_name_prefix: node['minio']['kes']['key_name_prefix'],
    vault_endpoint: node['metadata']['minio']['vault_endpoint'],
    vault_kv_name: node['metadata']['minio']['vault_kv_name'],
    vault_kv_path: node['metadata']['minio']['vault_kv_path'],
    vault_auth_role_id: node['metadata']['minio']['vault_auth_role_id'],
    vault_auth_secret_id: node['metadata']['minio']['vault_auth_secret_id']
  )
  sensitive true
  notifies :restart, 'service[kes]', :delayed
end

# Create KES systemd service
template node['minio']['kes']['systemd_path'] do
  source 'kes.service.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    user: node['minio']['kes']['user'],
    group: node['minio']['kes']['group'],
    config_path: node['minio']['kes']['server_config_path']
  )
  notifies :run, 'execute[systemctl-daemon-reload]', :immediately
  notifies :restart, 'service[kes]', :delayed
end

# Set proper ownership for KES files
bash 'set_kes_ownership' do
  code <<~BASH
    chown #{node['minio']['kes']['user']}:#{node['minio']['kes']['group']} -R #{node['minio']['kes']['config_dir']}
  BASH
  action :run
end

execute 'systemctl-daemon-reload' do
  command 'systemctl daemon-reload'
  action :nothing
end

# Enable and start KES service
service 'kes' do
  action [:enable, :start]
end

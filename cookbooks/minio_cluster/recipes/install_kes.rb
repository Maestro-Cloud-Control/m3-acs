#
# Cookbook:: minio
# Recipe:: install_kes
#
# Copyright:: 2023, The Authors, All Rights Reserved.

# Create KES user
if node['metadata']['minio_cluster']['configure_kes'] == 'true'
  user node['minio_cluster']['user'] do
    comment node['minio_cluster']['usercomm']
    system true
    manage_home false
  end

  group node['minio_cluster']['group'] do
    members node['minio_cluster']['user']
    action :create
  end
end

user node['minio_cluster']['kes']['user'] do
  comment 'KES service user'
  home node['minio_cluster']['kes']['home']
  system true
  manage_home false
  shell '/bin/false'
end

# Create KES group
group node['minio_cluster']['kes']['group'] do
  members node['minio_cluster']['kes']['user']
  action :create
end

# Create KES directories
[
  node['minio_cluster']['kes']['config_dir'],
  node['minio_cluster']['kes']['tls_dir']
].each do |dir|
  directory dir do
    owner node['minio_cluster']['kes']['user']
    group node['minio_cluster']['kes']['group']
    mode dir.include?('tls') ? '0700' : '0755'
    action :create
    recursive true
  end
end

# Create MinIO KES client directories (owned by minio user)
[
  node['minio_cluster']['kes_client']['dir'],
  "#{node['minio_cluster']['kes_client']['dir']}/tls"
].each do |dir|
  directory dir do
    owner node['minio_cluster']['user']
    group node['minio_cluster']['group']
    mode dir.include?('tls') ? '0700' : '0755'
    action :create
    recursive true
  end
end
  
# Download KES binary
remote_file '/usr/local/bin/kes' do
  source node['minio_cluster']['kes_url']
  owner node['minio_cluster']['kes']['user']
  group node['minio_cluster']['kes']['group']
  mode '0755'
  action :create
end

# Generate KES server certificates
bash 'generate_kes_server_certs' do
  code <<~BASH
    /usr/local/bin/kes identity new \
      --key #{node['minio_cluster']['kes']['server_key_path']} \
      --cert #{node['minio_cluster']['kes']['server_crt_path']} \
      --ip "#{node['minio_cluster']['kes']['server_ip']}" \
      --dns #{node['minio_cluster']['kes']['server_dns']}
  BASH
  creates node['minio_cluster']['kes']['server_crt_path']
  notifies :restart, 'service[kes]', :delayed
end

# Generate MinIO KES client certificates and extract identity
bash 'generate_minio_kes_client_certs' do
  code <<~BASH
    # Generate client certificates
    /usr/local/bin/kes identity new \
      --key=#{node['minio_cluster']['kes_client']['key_path']} \
      --cert=#{node['minio_cluster']['kes_client']['crt_path']} \
      #{node['minio_cluster']['kes_client']['name']} > /tmp/minio-client-identity
    
    # Extract API key
    grep "API key:" /tmp/minio-client-identity -C 2 | tail -n1 | awk '{print $1}' > #{node['minio_cluster']['kes_client']['api_key_file_path']}
    
    # Copy KES server cert for MinIO client
    cp #{node['minio_cluster']['kes']['server_crt_path']} #{node['minio_cluster']['kes_client']['server_tls_path']}
    
    # Set proper ownership for MinIO KES client files
    chown #{node['minio_cluster']['user']}:#{node['minio_cluster']['group']} #{node['minio_cluster']['kes_client']['key_path']}
    chown #{node['minio_cluster']['user']}:#{node['minio_cluster']['group']} #{node['minio_cluster']['kes_client']['crt_path']}
    chown #{node['minio_cluster']['user']}:#{node['minio_cluster']['group']} #{node['minio_cluster']['kes_client']['api_key_file_path']}
    chown #{node['minio_cluster']['user']}:#{node['minio_cluster']['group']} #{node['minio_cluster']['kes_client']['server_tls_path']}
    chown #{node['minio_cluster']['user']}:#{node['minio_cluster']['group']} -R #{node['minio_cluster']['kes_client']['dir']}
  BASH
  creates node['minio_cluster']['kes_client']['crt_path']
  notifies :restart, 'service[kes]', :delayed
end

# Read MinIO identity for KES config (computed from cert on every run)
ruby_block 'read_minio_identity' do
  block do
    cert_path = node['minio_cluster']['kes_client']['crt_path']
    if ::File.exist?(cert_path)
      result = shell_out("/usr/local/bin/kes identity of #{cert_path}")
      if result.exitstatus == 0
        # Use .split.last to get the hash regardless of whether the output
        # is "<hash>" or "Identity: <hash>" (changed in 2025 KES releases)
        node.run_state['minio_identity'] = result.stdout.strip.split.last
      end
    end
  end
  action :run
end

if node['platform_family'] == 'rhel'
  execute 'Open ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=#{node['minio_cluster']['kes']['port']}/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end

# Create KES configuration
template node['minio_cluster']['kes']['server_config_path'] do
  source 'kes-config.yaml.erb'
  owner node['minio_cluster']['kes']['user']
  group node['minio_cluster']['kes']['group']
  mode '0600'
  variables(
    server_ip: node['minio_cluster']['kes']['server_ip'],
    port: node['minio_cluster']['kes']['port'],
    server_key_path: node['minio_cluster']['kes']['server_key_path'],
    server_crt_path: node['minio_cluster']['kes']['server_crt_path'],
    minio_identity: lazy { node.run_state['minio_identity'] },
    vault_endpoint: node['metadata']['minio_cluster']['vault_endpoint'],
    vault_kv_name: node['metadata']['minio_cluster']['vault_kv_name'],
    vault_kv_path: node['metadata']['minio_cluster']['vault_kv_path'],
    vault_auth_role_id: node['metadata']['minio_cluster']['vault_auth_role_id'],
    vault_auth_secret_id: node['metadata']['minio_cluster']['vault_auth_secret_id']
  )
  sensitive true
  notifies :restart, 'service[kes]', :delayed
end

# Create KES systemd service
template node['minio_cluster']['kes']['systemd_path'] do
  source 'kes.service.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    user: node['minio_cluster']['kes']['user'],
    group: node['minio_cluster']['kes']['group'],
    config_path: node['minio_cluster']['kes']['server_config_path']
  )
  notifies :run, 'execute[systemctl-daemon-reload]', :immediately
  notifies :restart, 'service[kes]', :delayed
end

# Set proper ownership for KES files
bash 'set_kes_ownership' do
  code <<~BASH
    chown #{node['minio_cluster']['kes']['user']}:#{node['minio_cluster']['kes']['group']} -R #{node['minio_cluster']['kes']['config_dir']}
  BASH
  action :run
end

execute 'systemctl-daemon-reload' do
  command 'systemctl daemon-reload'
  action :nothing
end

# Enable and start KES service
service 'kes' do
  action [:enable, :restart]
end
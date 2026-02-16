#
# Cookbook:: minio
# Recipe:: minio
#
# Copyright:: 2023, The Authors, All Rights Reserved.

hostname = node['metadata']['minio']['hostname']
domain = node['metadata']['minio']['domain']
configure_ssl = node['metadata']['minio']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['minio']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['minio']['vault_service_name']

execute 'add hosts entry for minio' do
  command "echo '#{node['ipaddress']} #{hostname}.#{domain}' >> /etc/hosts"
  not_if "grep '#{hostname}.#{domain}' /etc/hosts"
  only_if { use_pki_cert }
end

case node['platform_family']
when 'debian'
  remote_file "#{Chef::Config['file_cache_path']}/minio.deb" do
    # source "#{node['minio']['source']}#{release_file}"
    source "#{node['minio']['source']}minio_#{node['minio']['stored_release']}_amd64.deb"
    mode '0644'
    action :create
  end

  dpkg_package 'minio' do
    source "#{Chef::Config['file_cache_path']}/minio.deb"
    action :install
  end
when 'rhel'
  remote_file "#{Chef::Config['file_cache_path']}/minio.rpm" do
    source "#{node['minio']['source']}minio-#{node['minio']['stored_release']}-1.x86_64.rpm"
    mode '0644'
    action :create
  end
  
  rpm_package 'minio' do
    source "#{Chef::Config['file_cache_path']}/minio.rpm"
    action :install
  end
end

remote_file "/usr/local/bin/mc" do
  source node['minio']['client_url']
  mode '0755'
  action :create
end

execute 'set_minio_capabilities' do
  command 'sudo setcap cap_net_bind_service=+ep /usr/local/bin/minio'
  action :run
end

if node['metadata']['minio']['add_data_volume'] == 'true'
  mount_path node['minio']['dir'] do
    device '/dev/nvme1n1'
    fstype 'ext4'
    mount_options 'defaults'
    owner node['minio']['user']
    group node['minio']['group']
    action :mount
  end
else
  directory node['minio']['dir'] do
    owner node['minio']['user']
    group node['minio']['group']
    mode '0700'
    action :create
    recursive true
  end
end

directory node['minio']['logdir'] do
  owner node['minio']['user']
  group node['minio']['group']
  mode '0755'
  action :create
  recursive true
end

log "Configure SSL: #{configure_ssl}, Use PKI Cert: #{use_pki_cert}" do
  level :info
end

if configure_ssl
  if use_pki_cert
    # Use Vault PKI for external certificates (Let's Encrypt from KV)
    directory "#{node['minio']['certs_dir']}/CAs" do
      owner node['minio']['user']
      group node['minio']['group']
      mode '0755'
      action :create
      recursive true
    end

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

    vault_certificates "#{hostname}.#{domain}" do
      certificate_type 'external'
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      kv_secret_path "*.#{domain}"
      output_dir "#{node['minio']['certs_dir']}"
      cert_filename 'public.crt'
      key_filename 'private.key'
      ca_filename 'CAs/public.crt'
      owner node['minio']['user']
      group node['minio']['group']
      mode '0644'
      action :create
    end
  else
    # Use ssl_certs resource for self-signed certificates
    ssl_certs 'minio_ca' do
      ca_name 'MinIO Root CA'
      output_dir "#{node['minio']['certs_dir']}"
      cluster false
      key_size 4096
      validity_days 3650
      organization 'MinIO Server'
      owner node['minio']['user']
      group node['minio']['group']
      action :create_ca
    end

    ssl_certs 'minio_server_cert' do
      output_dir "#{node['minio']['certs_dir']}"
      ca_dir "#{node['minio']['certs_dir']}"
      common_name "#{hostname}.#{domain}"
      san_dns [
        "#{hostname}.#{domain}"
      ]
      cert_filename 'public.crt'
      key_filename 'private.key'
      cert_validity_days 3650
      owner node['minio']['user']
      group node['minio']['group']
      action :generate_cert
    end

    ssl_certs 'minio_client_cert' do
      output_dir "#{node['minio']['certs_dir']}/client"
      ca_dir "#{node['minio']['certs_dir']}"
      common_name 'minio-client'
      san_dns ['minio-client']
      cert_filename 'public.crt'
      key_filename 'private.key'
      cert_validity_days 3650
      owner node['minio']['user']
      group node['minio']['group']
      action :generate_cert
    end

    # Create CAs directory and copy CA certificate for MinIO requirement
    directory "#{node['minio']['certs_dir']}/CAs" do
      owner node['minio']['user']
      group node['minio']['group']
      mode '0755'
      action :create
    end

    execute 'copy_ca_to_CAs_dir' do
      command "cp #{node['minio']['certs_dir']}/ca.crt #{node['minio']['certs_dir']}/CAs/public.crt && chown #{node['minio']['user']}:#{node['minio']['group']} #{node['minio']['certs_dir']}/CAs/public.crt && chmod 0644 #{node['minio']['certs_dir']}/CAs/public.crt"
      creates "#{node['minio']['certs_dir']}/CAs/public.crt"
      action :run
    end

  end
end

template '/etc/default/minio' do
  source 'minio.erb'
  owner node['minio']['user']
  group node['minio']['group']
  mode '0600'
  action :create
  notifies :restart, 'service[minio]'
  variables(
    volume: node['minio']['dir'],
    api_port: node['metadata']['minio']['api_port'] || '9000',
    console_port: node['metadata']['minio']['console_port'] || '9001',
    enable_ssl: node['metadata']['minio']['configure_ssl'] == 'true',
    certs_dir: node['minio']['certs_dir'],
    bind_address: '',
    root_user: 'minioadmin',
    root_password: node['metadata']['minio']['minio_root_password'],
    enable_kes: node['metadata']['minio']['configure_kes'] == 'true',
    kes_endpoint: node['minio']['kes_endpoint'],
    kes_client_crt_path: node['minio']['kes_client']['crt_path'],
    kes_client_key_path: node['minio']['kes_client']['key_path'],
    kes_key_name: "#{node['minio']['kes']['key_name_prefix']}#{node['metadata']['minio']['bucket_name'] || 'default'}",
    kes_server_tls_path: node['minio']['kes_client']['server_tls_path']
  )
  sensitive true
end

template '/etc/systemd/system/minio.service' do
  source 'minio.service.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    user: node['minio']['user'],
    group: node['minio']['group'],
    logdir: node['minio']['logdir']
  )
  notifies :run, 'execute[systemctl-daemon-reload]', :immediately
end

execute 'systemctl-daemon-reload' do
  command 'systemctl daemon-reload'
  action :nothing
end

service 'minio' do
  action [:enable, :start]
end

directory '/root/.mc/certs/CAs' do
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  recursive true
  only_if { node['metadata']['minio']['configure_ssl'] == 'true' }
end

template '/root/.mc/config.json' do
  source 'config.json.erb'
  owner 'root'
  group 'root'
  mode '0644'
  action :create
  variables(
    url: "https://#{hostname}.#{domain}:#{node['metadata']['minio']['api_port']}",
    user: 'minioadmin',
    pass: node['metadata']['minio']['minio_root_password']
  )
  sensitive true
  not_if { ::File.exist?("/root/adminusercreated") }
  only_if { node['metadata']['minio']['configure_ssl'] == 'true' }
end

ruby_block 'sleep' do
  block do
    sleep 10
  end
  action :run
end

if node['platform_family'] == 'rhel'
  execute 'Open ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=#{node['metadata']['minio']['api_port']}/tcp
    firewall-cmd --permanent --add-port=#{node['metadata']['minio']['console_port']}/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end

bash 'setup minio admin user' do
  code <<~BASH
    cp /etc/minio/certs/CAs/public.crt /root/.mc/certs/CAs/
    ls -la /root/.mc/certs/CAs/
    systemctl restart minio

    # Wait for MinIO health check
    echo "Waiting for MinIO cluster to initialize..."
    max_attempts=10
    attempt=1

    # Set PATH explicitly to ensure mc command is found
    export PATH="/usr/local/bin:$PATH"

    while [ $attempt -le $max_attempts ]; do
      echo "Attempt $attempt of $max_attempts to verify MinIO health..."
      
      # Add more debugging information
      echo "Checking if mc command is available..."
      which mc || echo "mc command not found in PATH"
      
      echo "Checking MinIO service status..."
      systemctl status minio --no-pager || echo "MinIO service check failed"
      
      if /usr/local/bin/mc alias set minio #{node['metadata']['minio']['configure_ssl'] == 'true' ? 'https' : 'http'}://#{hostname}.#{domain}:#{node['metadata']['minio']['api_port']} minioadmin #{node['metadata']['minio']['minio_root_password']}; then
        echo "MinIO is healthy and alias set succeeded."
        break
      else
        echo "Failed to set alias on attempt $attempt, retrying..."
        sleep 10
        attempt=$((attempt + 1))
      fi
    done

    if [ $attempt -gt $max_attempts ]; then
      echo "Failed to initialize MinIO after $max_attempts attempts."
      exit 1
    fi

    echo "Adding admin user..."
    /usr/local/bin/mc admin user add minio #{node['metadata']['minio']['minio_user_name']} #{node['metadata']['minio']['minio_user_password']} || exit 1
    /usr/local/bin/mc admin policy attach minio consoleAdmin --user #{node['metadata']['minio']['minio_user_name']} || exit 1
    touch /root/adminusercreated
  BASH
  cwd '/root'
  user 'root'
  live_stream true
  environment({
    'PATH' => '/usr/local/bin:/usr/bin:/bin:/sbin:/usr/sbin',
    'HOME' => '/root'
  })
  # sensitive true
  not_if { ::File.exist?("/root/adminusercreated") }
end



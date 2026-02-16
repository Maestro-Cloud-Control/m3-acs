#
# Cookbook:: minio
# Recipe:: minio
#
# Copyright:: 2023, The Authors, All Rights Reserved.

# General part of configuration

node.normal['shared']['cert_ready'] = 'false'
node_id = node['metadata']['minio_cluster']['node_id']
unique_id = node['metadata']['minio_cluster']['unique_id']
cluster_size = node['metadata']['minio_cluster']['cluster_size']
hostname = node['metadata']['minio_cluster']['hostname']
domain = node['metadata']['minio_cluster']['domain']
configure_ssl = node['metadata']['minio_cluster']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['minio_cluster']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['minio_cluster']['vault_service_name']
api_port = node['metadata']['minio_cluster']['api_port'] || '9000'
console_port = node['metadata']['minio_cluster']['console_port'] || '9001'

log 'Standard installation...' do
  level :info
end

case node['platform_family']
when 'debian'
  remote_file "#{Chef::Config['file_cache_path']}/minio.deb" do
    source "#{node['minio_cluster']['source']}minio_#{node['minio_cluster']['stored_release']}_amd64.deb"
    mode '0644'
    action :create
  end

  dpkg_package 'minio' do
    source "#{Chef::Config['file_cache_path']}/minio.deb"
    action :install
  end
when 'rhel'
  remote_file "#{Chef::Config['file_cache_path']}/minio.rpm" do
    source "#{node['minio_cluster']['source']}minio-#{node['minio_cluster']['stored_release']}-1.x86_64.rpm"
    mode '0644'
    action :create
  end
  
  rpm_package 'minio' do
    source "#{Chef::Config['file_cache_path']}/minio.rpm"
    action :install
  end
end

remote_file "/usr/local/bin/mc" do
  source node['minio_cluster']['client_url']
  mode '0755'
  action :create
end

# Create user and group BEFORE any directory/mount operations
if node['metadata']['minio_cluster']['configure_kes'] != 'true'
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

directory node['minio_cluster']['dir'] do
  owner node['minio_cluster']['user']
  group node['minio_cluster']['group']
  mode '0700'
  action :create
  recursive true
end

mount_path node['minio_cluster']['dir'] do
  device node['minio_cluster']['data_device']
  fstype 'ext4'
  mount_options 'defaults'
  owner node['minio_cluster']['user']
  group node['minio_cluster']['group']
  action :mount
  only_if { node['metadata']['minio_cluster']['add_data_volume'] == 'true' }
end

directory node['minio_cluster']['logdir'] do
  owner node['minio_cluster']['user']
  group node['minio_cluster']['group']
  mode '0755'
  action :create
  recursive true
end

# Configure firewall for RHEL systems
if platform_family?('rhel')  
  execute "firewall-cmd --permanent --add-port=#{api_port}/tcp" do
    command "firewall-cmd --permanent --add-port=#{api_port}/tcp"
    action :run
    only_if 'which firewall-cmd'
  end
  
  execute "firewall-cmd --permanent --add-port=#{console_port}/tcp" do
    command "firewall-cmd --permanent --add-port=#{console_port}/tcp"
    action :run
    only_if 'which firewall-cmd'
  end
  
  execute 'firewall-cmd --reload' do
    command 'firewall-cmd --reload'
    action :run
    only_if 'which firewall-cmd'
  end
end

ruby_block 'sleep' do
  block do
    sleep 10
  end
  action :run
end

if configure_ssl
  if use_pki_cert
    # Use Vault PKI for external certificates (Let's Encrypt from KV)
    directory "#{node['minio_cluster']['certs_dir']}/CAs" do
      owner node['minio_cluster']['user']
      group node['minio_cluster']['group']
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
      output_dir "#{node['minio_cluster']['certs_dir']}"
      cert_filename 'public.crt'
      key_filename 'private.key'
      ca_filename 'CAs/public.crt'
      owner node['minio_cluster']['user']
      group node['minio_cluster']['group']
      mode '0644'
      action :create
    end
  else
    ssl_certs 'minio_cluster_ca' do
      ca_name 'MinIO Cluster Root CA'
      output_dir "#{node['minio_cluster']['certs_dir']}"
      cluster true
      node_id node_id
      unique_id unique_id
      role_name 'minio_cluster'
      key_size 4096
      validity_days 3650
      organization 'MinIO Cluster'
      owner node['minio_cluster']['user']
      group node['minio_cluster']['group']
      action :create_ca
    end

    # All nodes generate their own certificates
    ssl_certs 'minio_server_cert' do
      output_dir "#{node['minio_cluster']['certs_dir']}"
      common_name "#{hostname}.#{domain}"
      san_dns [
        "#{hostname}.#{domain}",
        "#{hostname.gsub(/\d+$/, '')}.#{domain}"
      ]
      cert_filename 'public.crt'
      key_filename 'private.key'
      cert_validity_days 3650
      owner node['minio_cluster']['user']
      group node['minio_cluster']['group']
      action :generate_cert
    end

    # Create CAs directory and copy CA certificate for MinIO requirement
    directory "#{node['minio_cluster']['certs_dir']}/CAs" do
      owner node['minio_cluster']['user']
      group node['minio_cluster']['group']
      mode '0755'
      action :create
    end

    execute 'copy_ca_to_CAs_dir' do
      command "cp #{node['minio_cluster']['certs_dir']}/ca.crt #{node['minio_cluster']['certs_dir']}/CAs/public.crt && chown #{node['minio_cluster']['user']}:#{node['minio_cluster']['group']} #{node['minio_cluster']['certs_dir']}/CAs/public.crt && chmod 0644 #{node['minio_cluster']['certs_dir']}/CAs/public.crt"
      creates "#{node['minio_cluster']['certs_dir']}/CAs/public.crt"
      action :run
    end
  end
end

template '/etc/default/minio' do
  source 'minio.erb'
  owner node['minio_cluster']['user']
  group node['minio_cluster']['group']
  mode '0600'
  action :create
  notifies :restart, 'service[minio]'
  variables(
    api_port: api_port,
    console_port: console_port,
    ssl_enabled: configure_ssl,
    certs_dir: node['minio_cluster']['certs_dir'],
    fqdns: lazy { 
      protocol = configure_ssl ? 'https' : 'http'
      "#{protocol}://#{hostname.gsub(/\d+$/, '')}{1...#{cluster_size}}.#{domain}:#{api_port}#{node['minio_cluster']['dir']}"
    },
    root_user: 'minioadmin',
    root_password: node['metadata']['minio_cluster']['minio_root_password'],
    enable_kes: node['metadata']['minio_cluster']['configure_kes'] == 'true',
    kes_endpoint: node['minio_cluster']['kes_endpoint'],
    kes_client_crt_path: node['minio_cluster']['kes_client']['crt_path'],
    kes_client_key_path: node['minio_cluster']['kes_client']['key_path'],
    kes_key_name: "minio-default",
    kes_server_tls_path: node['minio_cluster']['kes_client']['server_tls_path']
  )
  sensitive true
end

# General part of configuration

template '/etc/systemd/system/minio.service' do
  source 'minio.service.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    user: node['minio_cluster']['user'],
    group: node['minio_cluster']['group'],
    logdir: node['minio_cluster']['logdir']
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

if node_id == "1"
  bash 'initialize minio client' do
    code <<~BASH
      cd /root
      /usr/local/bin/mc ls
    BASH
    user 'root'
    sensitive true
    not_if { ::File.exist?("/root/adminusercreated") }
  end

  ruby_block 'sleep' do
    block do
      sleep 10
    end
    action :run
  end

  bash 'setup minio admin user' do
    code <<-CODE
      #{configure_ssl ? 'cp /etc/minio/certs/CAs/public.crt /root/.mc/certs/CAs/' : '# SSL disabled, skipping certificate copy'}
      #{configure_ssl ? 'ls -la /root/.mc/certs/CAs/' : 'echo "Running in non-SSL mode"'}
      systemctl restart minio

      # Wait for MinIO health check
      echo "Waiting for MinIO cluster to initialize..."
      max_attempts=10
      attempt=1
      protocol="#{configure_ssl ? 'https' : 'http'}"

      # Set PATH explicitly to ensure mc command is found
      export PATH="/usr/local/bin:$PATH"

      while [ $attempt -le $max_attempts ]; do
        echo "Attempt $attempt of $max_attempts to verify MinIO health..."
        
        # Add more debugging information
        echo "Checking if mc command is available..."
        which mc || echo "mc command not found in PATH"
        
        echo "Checking MinIO service status..."
        systemctl status minio --no-pager || echo "MinIO service check failed"
        
        echo "Attempting to connect using ${protocol}://#{hostname}.#{domain}:#{node['metadata']['minio_cluster']['api_port']}"
        if /usr/local/bin/mc alias set minio ${protocol}://#{hostname}.#{domain}:#{node['metadata']['minio_cluster']['api_port']} minioadmin #{node['metadata']['minio_cluster']['minio_root_password']}; then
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
      /usr/local/bin/mc admin user add minio #{node['metadata']['minio_cluster']['minio_user_name']} #{node['metadata']['minio_cluster']['minio_user_password']} || exit 1
      /usr/local/bin/mc admin policy attach minio consoleAdmin --user #{node['metadata']['minio_cluster']['minio_user_name']} || exit 1
      touch /root/adminusercreated
    CODE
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
end

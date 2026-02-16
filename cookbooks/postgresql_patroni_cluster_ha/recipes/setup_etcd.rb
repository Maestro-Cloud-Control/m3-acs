#
# Cookbook:: postgresql_patroni_cluster_ha
# Recipe:: install_etcd
#
# Installs etcd for PostgreSQL Patroni cluster
#


etcd_version = node['etcd']['version']

unique_id = node['metadata']['postgresql_patroni_cluster_ha']['unique_id']
hostname = node['metadata']['postgresql_patroni_cluster_ha']['hostname']
domain = node['metadata']['postgresql_patroni_cluster_ha']['domain']
configure_ssl = node['metadata']['postgresql_patroni_cluster_ha']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['postgresql_patroni_cluster_ha']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['postgresql_patroni_cluster_ha']['vault_service_name']

package ['wget', 'tar'] do
  action :install
end

remote_file "#{Chef::Config['file_cache_path']}/etcd-v#{etcd_version}-linux-amd64.tar.gz" do
  source node['etcd']['bin_url']
  mode '0644'
  action :create
  not_if { ::File.exist?('/usr/local/bin/etcd') }
end

execute 'extract and install etcd' do
  command <<-EOH
    cd #{Chef::Config['file_cache_path']}
    tar xzf etcd-v#{etcd_version}-linux-amd64.tar.gz
    cd etcd-v#{etcd_version}-linux-amd64
    cp etcd etcdctl etcdutl /usr/local/bin/
    chmod +x /usr/local/bin/etcd /usr/local/bin/etcdctl /usr/local/bin/etcdutl
  EOH
  action :run
  not_if { ::File.exist?('/usr/local/bin/etcd') }
end

group node['etcd']['group'] do
  action :create
  system true
end

user node['etcd']['user'] do
  group node['etcd']['group']
  home '/var/lib/etcd'
  shell '/bin/false'
  system true
  action :create
end

directory node['etcd']['data_dir'] do
  owner node['etcd']['user']
  group node['etcd']['group']
  mode '0700'
  action :create
end

directory node['etcd']['config_dir'] do
  owner node['etcd']['user']
  group node['etcd']['group']
  mode '0755'
  action :create
end

cluster_info = wait_for_patroni_cluster_nodes(unique_id, domain)
store_patroni_cluster_info(cluster_info)

execute 'Add patroni cluster hosts' do
  command lazy {
    hosts_entries = build_patroni_hosts_entries(cluster_info)
    "echo '# PostgreSQL Patroni Cluster nodes' >> /etc/hosts && echo '#{hosts_entries}' >> /etc/hosts"
  }
  not_if { ::File.read('/etc/hosts').include?('PostgreSQL Patroni Cluster nodes') || use_pki_cert }
  action :run
end

# Get current node info
current_node_id = node['metadata']['postgresql_patroni_cluster_ha']['node_id']
current_node_info = cluster_info['etcd_nodes'].find { |n| n['node_id'] == current_node_id }

# Build etcd cluster configuration
etcd_cluster_members = cluster_info['etcd_nodes'].map do |etcd_node|
  etcd_name = etcd_node['node_id']
  protocol = configure_ssl ? 'https' : 'http'
  "#{etcd_name}=#{protocol}://#{etcd_node['dns_name']}:2380"
end.join(',')

# Setup SSL certificates if enabled (only on etcd1)
if configure_ssl 
  if !use_pki_cert
    if current_node_id == 'etcd1'
      # Generate self-signed certificates for the cluster
      cluster_certs node['etcd']['certs_dir'] do
        cluster_nodes cluster_info
        domain domain
        owner node['etcd']['user']
        group node['etcd']['group']
        action :create
        not_if { ::File.exist?("#{node['etcd']['certs_dir']}/rootCA.crt") }
      end

      # Store certificates in node attributes for sharing with PostgreSQL, Patroni and HAProxy nodes
      ruby_block 'Store certificates in node attributes' do
        block do
          node.normal['shared'] ||= {}
          node.normal['shared']['root_ca_crt'] = ::File.read("#{node['etcd']['certs_dir']}/rootCA.crt")
          node.normal['shared']['root_ca_key'] = ::File.read("#{node['etcd']['certs_dir']}/rootCA.key")
          
          # Store certificates for each PostgreSQL node
          cluster_info['psql_nodes'].each do |psql_node|
            node_id = psql_node['node_id']
            node.normal['shared']["#{node_id}_server_key"] = ::File.read("#{node['etcd']['certs_dir']}/#{node_id}/server.key")
            node.normal['shared']["#{node_id}_server_crt"] = ::File.read("#{node['etcd']['certs_dir']}/#{node_id}/server.crt")
          end
          
          # Store certificates for each etcd node
          cluster_info['etcd_nodes'].each do |etcd_node|
            node_id = etcd_node['node_id']
            node.normal['shared']["#{node_id}_server_key"] = ::File.read("#{node['etcd']['certs_dir']}/#{node_id}/server.key")
            node.normal['shared']["#{node_id}_server_crt"] = ::File.read("#{node['etcd']['certs_dir']}/#{node_id}/server.crt")
          end
          
          # Store certificates for each HAProxy node
          cluster_info['haproxy_nodes'].each do |haproxy_node|
            node_id = haproxy_node['node_id']
            node.normal['shared']["#{node_id}_pem"] = ::File.read("#{node['etcd']['certs_dir']}/#{node_id}/haproxy.pem")
          end
          
          # Store client certificates
          node.normal['shared']['client_key'] = ::File.read("#{node['etcd']['certs_dir']}/client/client.key")
          node.normal['shared']['client_crt'] = ::File.read("#{node['etcd']['certs_dir']}/client/client.crt")
          
          node.normal['shared']['cert_ready'] = 'true'
          node.save
          
          Chef::Log.info("Stored all cluster certificates in node attributes for distribution")
        end
        only_if { ::File.exist?("#{node['etcd']['certs_dir']}/rootCA.crt") }
      end
    else
      ruby_block 'Wait for certificate generation on etcd1...' do
        block do
          require 'chef/search/query'
          query = Chef::Search::Query.new
          tries = 0
          cert_ready = nil
          until cert_ready == 'true' || tries >= 60
            search_result = query.search(:node, "metadata_postgresql_patroni_cluster_ha_unique_id:#{unique_id} AND metadata_postgresql_patroni_cluster_ha_node_id:etcd1 AND shared_cert_ready:true")
            unless search_result.first.empty?
              cert_ready = search_result.first.first['shared']['cert_ready']
            end
            Chef::Log.info("Waiting for certificate generation on etcd1... #{cert_ready}")
            sleep 10
            tries += 1
          end

          if cert_ready != 'true'
            raise 'Certificate generation on etcd1 timed out.'
          end
          
          Chef::Log.info("Certificate generation completed. Retrieving certificates from etcd1...")
          etcd1_node = search_result.first.first
          node.normal['shared'] ||= {}
          node.normal['shared']['root_ca_crt'] = etcd1_node['shared']['root_ca_crt']
          node.normal['shared']["#{current_node_id}_server_key"] = etcd1_node['shared']["#{current_node_id}_server_key"]
          node.normal['shared']["#{current_node_id}_server_crt"] = etcd1_node['shared']["#{current_node_id}_server_crt"]
          node.save
        end
        action :run
      end

      directory node['etcd']['certs_dir'] do
        owner node['etcd']['user']
        group node['etcd']['group']
        mode '0755'
        recursive true
        action :create
      end

      directory "#{node['etcd']['certs_dir']}/#{current_node_id}" do
        owner node['etcd']['user']
        group node['etcd']['group']
        mode '0755'
        action :create
      end

      file "#{node['etcd']['certs_dir']}/#{current_node_id}/rootCA.crt" do
        content lazy { node['shared']['root_ca_crt'] }
        owner node['etcd']['user']
        group node['etcd']['group']
        mode '0644'
        action :create
      end

      file "#{node['etcd']['certs_dir']}/#{current_node_id}/server.key" do
        content lazy { node['shared']["#{current_node_id}_server_key"] }
        owner node['etcd']['user']
        group node['etcd']['group']
        mode '0600'
        action :create
      end

      file "#{node['etcd']['certs_dir']}/#{current_node_id}/server.crt" do
        content lazy { node['shared']["#{current_node_id}_server_crt"] }
        owner node['etcd']['user']
        group node['etcd']['group']
        mode '0644'
        action :create
      end
    end
  else
    # Use Vault PKI for certificate management
    ruby_block 'Retrieve Vault PKI credentials for etcd' do
      block do
        extend Eporch2::Helpers
        vault_details = find_vault_pki_service(vault_service_name)
        node.run_state['vault_pki_token'] = vault_details[:token]
        node.run_state['vault_pki_url'] = vault_details[:url]
        Chef::Log.info("Using Vault PKI server at #{vault_details[:url]}")
      end
      action :run
    end
    
    directory node['etcd']['certs_dir'] do
      owner node['etcd']['user']
      group node['etcd']['group']
      mode '0755'
      recursive true
      action :create
    end

    directory "#{node['etcd']['certs_dir']}/#{current_node_id}" do
      owner node['etcd']['user']
      group node['etcd']['group']
      mode '0755'
      action :create
    end

    # # Get all etcd node hostnames for SANs
    # etcd_nodes_sans = []
    # cluster_info['etcd_nodes'].each do |etcd_node|
    #   etcd_nodes_sans << "#{etcd_node['node_id']}.#{domain}"
    # end
    # etcd_nodes_sans << "etcd.#{domain}"
    # etcd_nodes_sans << "etcd.internal.#{domain}"
    
    # Retrieve etcd mTLS certificate from Vault PKI
    vault_certificates "#{current_node_id}.#{domain}" do
      certificate_type 'mtls'
      fqdn "#{hostname}.#{domain}"
      alt_names ["#{hostname}.#{domain}"]
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      output_dir "#{node['etcd']['certs_dir']}/#{current_node_id}"
      cert_filename 'server.crt'
      key_filename 'server.key'
      ca_filename 'rootCA.crt'
      owner node['etcd']['user']
      group node['etcd']['group']
      mode '0600'
      action :create
    end

    Chef::Log.info("SSL certificates from Vault PKI configured for etcd node #{current_node_id}")
  end
end



# Create etcd systemd service file
template '/etc/systemd/system/etcd.service' do
  source 'etcd.service.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    configure_ssl: configure_ssl,
    etcd_name: current_node_id,
    etcd_data_dir: node['etcd']['data_dir'],
    etcd_listen_client_urls: configure_ssl ? 'https://0.0.0.0:2379' : 'http://0.0.0.0:2379',
    etcd_advertise_client_urls: configure_ssl ? "https://#{current_node_info['dns_name']}:2379" : "http://#{current_node_info['dns_name']}:2379",
    etcd_listen_peer_urls: configure_ssl ? 'https://0.0.0.0:2380' : 'http://0.0.0.0:2380',
    etcd_initial_advertise_peer_urls: configure_ssl ? "https://#{current_node_info['dns_name']}:2380" : "http://#{current_node_info['dns_name']}:2380",
    etcd_initial_cluster: etcd_cluster_members,
    etcd_initial_cluster_state: 'new',
    etcd_initial_cluster_token: "etcd-cluster-#{unique_id}",
    certs_dir: "#{node['etcd']['certs_dir']}/#{current_node_id}"
  )
  notifies :run, 'execute[systemd-reload]', :immediately
  notifies :restart, 'service[etcd]', :delayed
end

execute 'systemd-reload' do
  command 'systemctl daemon-reload'
  action :nothing
end

# Configure firewall for etcd
case node['platform_family']
when 'debian', 'ubuntu'
  # Configure ufw if enabled
  execute 'allow etcd client port in ufw' do
    command 'ufw allow 2379/tcp'
    action :run
    only_if 'which ufw && ufw status | grep -q "Status: active"'
  end

  execute 'allow etcd peer port in ufw' do
    command 'ufw allow 2380/tcp'
    action :run
    only_if 'which ufw && ufw status | grep -q "Status: active"'
  end

when 'rhel', 'fedora'
  # Configure firewall-cmd if enabled
  execute 'allow etcd ports in firewalld' do
    command 'firewall-cmd --permanent --add-port=2379/tcp --add-port=2380/tcp && firewall-cmd --reload'
    action :run
    only_if 'which firewall-cmd && systemctl is-active firewalld'
  end
end

# Enable and start etcd service
service 'etcd' do
  action [:enable, :start]
end

# Generate etcd authentication passwords (only on etcd1)
if current_node_id == 'etcd1'
  ruby_block 'generate_etcd_passwords' do
    block do
      unless node['etcd']['auth']['root_password']
        node.normal['etcd']['auth']['root_password'] = SecureRandom.hex(16)
        node.save
      end
      unless node['etcd']['auth']['patroni_password']
        node.normal['etcd']['auth']['patroni_password'] = SecureRandom.hex(16)
        node.save
      end
    end
    action :run
  end

  # Wait for etcd to be healthy before enabling auth
  execute 'wait for etcd to be ready' do
    command lazy {
      protocol = configure_ssl ? 'https' : 'http'
      endpoint = configure_ssl ? current_node_info['dns_name'] : '127.0.0.1'
      cacert = configure_ssl ? "--cacert #{node['etcd']['certs_dir']}/#{current_node_id}/rootCA.crt --cert #{node['etcd']['certs_dir']}/#{current_node_id}/server.crt --key #{node['etcd']['certs_dir']}/#{current_node_id}/server.key" : ''
      "for i in {1..30}; do etcdctl --endpoints=#{protocol}://#{endpoint}:2379 #{cacert} endpoint health && break || sleep 2; done"
    }
    action :run
    retries 3
    retry_delay 5
  end

  # Enable etcd authentication (only on etcd1 after cluster is ready)
  execute 'enable etcd authentication' do
    command lazy {
      protocol = configure_ssl ? 'https' : 'http'
      endpoint = configure_ssl ? current_node_info['dns_name'] : '127.0.0.1'
      cacert = configure_ssl ? "--cacert #{node['etcd']['certs_dir']}/#{current_node_id}/rootCA.crt --cert #{node['etcd']['certs_dir']}/#{current_node_id}/server.crt --key #{node['etcd']['certs_dir']}/#{current_node_id}/server.key" : ''
      <<-EOH
        set -e
        
        # Create root user
        etcdctl --endpoints=#{protocol}://#{endpoint}:2379 #{cacert} user add root:#{node['etcd']['auth']['root_password']}
        
        # Grant root role to root user
        etcdctl --endpoints=#{protocol}://#{endpoint}:2379 #{cacert} user grant-role root root
        
        # Create patroni role with full access to /service/ namespace
        etcdctl --endpoints=#{protocol}://#{endpoint}:2379 #{cacert} role add #{node['etcd']['auth']['patroni_role']}
        
        # Grant permissions to patroni role
        etcdctl --endpoints=#{protocol}://#{endpoint}:2379 #{cacert} role grant-permission #{node['etcd']['auth']['patroni_role']} readwrite --prefix /service/
        
        # Create patroni user
        etcdctl --endpoints=#{protocol}://#{endpoint}:2379 #{cacert} user add #{node['etcd']['auth']['patroni_user']}:#{node['etcd']['auth']['patroni_password']}
        
        # Grant patroni role to patroni user
        etcdctl --endpoints=#{protocol}://#{endpoint}:2379 #{cacert} user grant-role #{node['etcd']['auth']['patroni_user']} #{node['etcd']['auth']['patroni_role']}
        
        # Enable authentication
        etcdctl --endpoints=#{protocol}://#{endpoint}:2379 #{cacert} auth enable
      EOH
    }
    action :run
    live_stream true
    not_if { node['etcd']['auth']['setup_completed'] }
    retries 3
    retry_delay 10
  end

  # Store passwords in shared attributes for Patroni nodes
  ruby_block 'Store etcd passwords in shared attributes' do
    block do
      node.normal['shared']['etcd_patroni_user'] = node['etcd']['auth']['patroni_user']
      node.normal['shared']['etcd_patroni_password'] = node['etcd']['auth']['patroni_password']
      node.normal['etcd']['auth']['setup_completed'] = true
      node.save
      Chef::Log.info("Stored etcd authentication credentials in shared attributes")
    end
    action :run
  end
end



Chef::Log.info("etcd #{etcd_version} installed and configured successfully")
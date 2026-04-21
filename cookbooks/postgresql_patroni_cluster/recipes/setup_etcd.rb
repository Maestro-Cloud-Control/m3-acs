#
# Cookbook:: postgresql_patroni_cluster
# Recipe:: install_etcd
#
# Installs etcd for PostgreSQL Patroni cluster
#

unique_id = node['metadata']['postgresql_patroni_cluster']['unique_id']
node_id = node['metadata']['postgresql_patroni_cluster']['node_id']
etcd_version = node['etcd']['version']
hostname = node['metadata']['postgresql_patroni_cluster']['hostname']
domain = node['metadata']['postgresql_patroni_cluster']['domain']
configure_ssl = node['metadata']['postgresql_patroni_cluster']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['postgresql_patroni_cluster']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['postgresql_patroni_cluster']['vault_service_name']
etcd_patroni_user_password = node['metadata']['postgresql_patroni_cluster']['etcd_user_password']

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

directory node['etcd']['certs_dir'] do
  owner node['etcd']['user']
  group node['etcd']['group']
  mode '0700'
  recursive true
  action :create
end

directory node['etcd']['config_dir'] do
  owner node['etcd']['user']
  group node['etcd']['group']
  mode '0755'
  action :create
end
# Populate etcd data from cluster_data resource
ruby_block 'populate_etcd_cluster_data' do
  block do
    cluster_nodes = node.run_state['ppc_cluster_nodes']

    # Build etcd members list from nodes where hostname contains 'etcd'
    protocol = configure_ssl ? 'https' : 'http'
    etcd_members = cluster_nodes.select { |n| n['hostname'] =~ /etcd/i }.map do |n|
      node_hostname = n['hostname']
      node_domain = n['domain'] || domain
      fqdn = "#{node_hostname}.#{node_domain}"
      "#{node_hostname}=#{protocol}://#{fqdn}:2380"
    end.join(',')

    node.run_state['etcd_members'] = etcd_members
    Chef::Log.info("ETCD cluster members: #{etcd_members}")
  end
  action :run
end

# Setup SSL certificates if enabled
if configure_ssl
  if use_pki_cert
    # Use Vault PKI for certificates
    ruby_block 'Retrieve Vault PKI credentials for PPC' do
      block do
        extend Eporch2::Helpers
        vault_details = find_vault_pki_service(vault_service_name)
        node.run_state['vault_pki_token'] = vault_details[:token]
        node.run_state['vault_pki_url'] = vault_details[:url]
        Chef::Log.info("Using Vault PKI server at #{vault_details[:url]}")
      end
      action :run
    end

    # Retrieve etcd mTLS certificate from Vault PKI
    vault_certificates "#{hostname}.#{domain}" do
      certificate_type 'mtls'
      fqdn "#{hostname}.#{domain}"
      alt_names ["#{hostname}.#{domain}"]
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      output_dir node['etcd']['certs_dir']
      cert_filename 'server.crt'
      key_filename 'server.key'
      ca_filename 'ca.crt'
      owner node['etcd']['user']
      group node['etcd']['group']
      mode '0600'
      action :create
    end
  else
    # Use ssl_certs resource for self-signed certificates
    ssl_certs 'ppc_cluster_ca' do
      ca_name 'PostgreSQL Patroni Cluster Root CA'
      output_dir node['etcd']['certs_dir']
      cluster true
      ca_node_id "etcd1"
      node_id node_id
      unique_id unique_id
      role_name 'postgresql_patroni_cluster'
      key_size 4096
      validity_days 3650
      organization 'PostgreSQL Patroni Cluster'
      ca_cert_filename 'ca.crt'
      ca_key_filename 'ca.key'
      owner node['etcd']['user']
      group node['etcd']['group']
      action :create_ca
    end

    # Generate Kafka server certificate with SANs
    ssl_certs 'etcd_server_cert' do
      output_dir node['etcd']['certs_dir']
      ca_node_id "etcd1"
      common_name "#{hostname}.#{domain}"
      san_dns ["#{hostname}.#{domain}"]
      san_ip []
      cert_name 'server'
      cert_validity_days 3650
      owner node['etcd']['user']
      group node['etcd']['group']
      action :generate_cert
    end
  end
end

template "#{node['etcd']['config_dir']}/etcd.conf" do
  source 'etcd.conf.erb'
  owner node['etcd']['user']
  group node['etcd']['group']
  mode '0640'
  variables(
    configure_ssl: configure_ssl,
    etcd_data_dir: node['etcd']['data_dir'],
    etcd_name: hostname,
    etcd_listen_client_urls: configure_ssl ? 'https://0.0.0.0:2379' : 'http://0.0.0.0:2379',
    etcd_advertise_client_urls: configure_ssl ? "https://#{hostname}.#{domain}:2379" : "http://#{hostname}.#{domain}:2379",
    etcd_listen_peer_urls: configure_ssl ? 'https://0.0.0.0:2380' : 'http://0.0.0.0:2380',
    etcd_initial_advertise_peer_urls: configure_ssl ? "https://#{hostname}.#{domain}:2380" : "http://#{hostname}.#{domain}:2380",
    etcd_initial_cluster: lazy { node.run_state['etcd_members'] },
    etcd_initial_cluster_state: 'new',
    etcd_initial_cluster_token: "etcd-cluster-#{unique_id}",
    certs_dir: node['etcd']['certs_dir']
  )
  notifies :run, 'execute[systemd-reload]', :immediately
  notifies :restart, 'service[etcd]', :delayed
end

template '/etc/systemd/system/etcd.service' do
  source 'etcd.service.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    configure_ssl: configure_ssl,
    etcd_env_file: "#{node['etcd']['config_dir']}/etcd.conf"
  )
  notifies :run, 'execute[systemd-reload]', :immediately
  notifies :restart, 'service[etcd]', :delayed
end

execute 'systemd-reload' do
  command 'systemctl daemon-reload'
  action :nothing
end

if node['platform_family'] == 'rhel'
  execute 'Open ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=2379/tcp
    firewall-cmd --permanent --add-port=2380/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end

  execute 'Add SELinux port exceptions for ETCD' do
    command <<-EOF
    semanage port -a -t http_port_t -p tcp 2379 || semanage port -m -t http_port_t -p tcp 2379
    semanage port -a -t http_port_t -p tcp 2380 || semanage port -m -t http_port_t -p tcp 2380
    EOF
    action :run
    only_if { `getenforce`.chomp != 'Disabled' }
  end
end

# Enable and start etcd service
service 'etcd' do
  action [:enable, :start]
end

# Generate etcd authentication passwords (only on etcd1)
if node_id == 'etcd1'
  ruby_block 'Generate ETCD root user password' do
    block do
      unless node['etcd']['auth']['root_password']
        node.normal['etcd']['auth']['root_password'] = SecureRandom.hex(16)
        node.save
      end
    end
    action :run
    not_if { ::File.exist?("#{node['etcd']['config_dir']}/.auth_enabled") }
  end
  # Wait for etcd to be healthy before enabling auth
  execute 'wait for etcd to be ready' do
    command lazy {
      protocol = configure_ssl ? 'https' : 'http'
      endpoint = configure_ssl ? "#{hostname}.#{domain}" : '127.0.0.1'
      cacert = configure_ssl ? "--cacert #{node['etcd']['certs_dir']}/ca.crt --cert #{node['etcd']['certs_dir']}/server.crt --key #{node['etcd']['certs_dir']}/server.key" : ''
      "for i in {1..30}; do etcdctl --endpoints=#{protocol}://#{endpoint}:2379 #{cacert} endpoint health && break || sleep 2; done"
    }
    action :run
    retries 3
    retry_delay 5
    not_if { ::File.exist?("#{node['etcd']['config_dir']}/.auth_enabled") }
  end

  # Enable etcd authentication (only on etcd1 after cluster is ready)
  execute 'enable etcd authentication' do
    command lazy {
      protocol = configure_ssl ? 'https' : 'http'
      endpoint = configure_ssl ? "#{hostname}.#{domain}" : '127.0.0.1'
      cacert = configure_ssl ? "--cacert #{node['etcd']['certs_dir']}/ca.crt --cert #{node['etcd']['certs_dir']}/server.crt --key #{node['etcd']['certs_dir']}/server.key" : ''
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
        etcdctl --endpoints=#{protocol}://#{endpoint}:2379 #{cacert} user add #{node['etcd']['auth']['patroni_user']}:#{etcd_patroni_user_password}
        
        # Grant patroni role to patroni user
        etcdctl --endpoints=#{protocol}://#{endpoint}:2379 #{cacert} user grant-role #{node['etcd']['auth']['patroni_user']} #{node['etcd']['auth']['patroni_role']}
        
        # Enable authentication
        etcdctl --endpoints=#{protocol}://#{endpoint}:2379 #{cacert} auth enable

        touch #{node['etcd']['config_dir']}/.auth_enabled
      EOH
    }
    cwd node['etcd']['config_dir']
    action :run
    live_stream true
    not_if { ::File.exist?("#{node['etcd']['config_dir']}/.auth_enabled") }
    retries 3
    retry_delay 10
  end
end

Chef::Log.info("etcd #{etcd_version} installed and configured successfully")
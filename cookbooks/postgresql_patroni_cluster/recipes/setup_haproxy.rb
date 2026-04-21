#
# Cookbook:: postgresql_patroni_cluster
# Recipe:: install_haproxy
#
# Installs and configures HAProxy for PostgreSQL load balancing
#

# Get cluster configuration from metadata
unique_id = node['metadata']['postgresql_patroni_cluster']['unique_id']
node_id = node['metadata']['postgresql_patroni_cluster']['node_id']
hostname = node['metadata']['postgresql_patroni_cluster']['hostname']
domain = node['metadata']['postgresql_patroni_cluster']['domain']
configure_ssl = node['metadata']['postgresql_patroni_cluster']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['postgresql_patroni_cluster']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['postgresql_patroni_cluster']['vault_service_name']

package 'haproxy' do
  action :install
end

directory '/run/haproxy' do
  owner node['haproxy']['user']
  group node['haproxy']['group']
  mode '0700'
  action :create
end

directory node['haproxy']['certs_dir'] do
  owner node['haproxy']['user']
  group node['haproxy']['group']
  mode '0700'
  action :create
end

if node['platform_family'] == 'rhel'
  # Ensure haproxy service is started after network is up
  execute 'set haproxy service capabilities' do
    command <<-EOH
      setcap cap_net_bind_service=+ep /usr/sbin/haproxy;
      semanage port -a -t http_port_t -p tcp 5432;
      semanage port -a -t http_port_t -p tcp 5433;
      semanage port -a -t http_port_t -p tcp 7000;
      setsebool -P haproxy_connect_any 1
    EOH
    action :run
  end
end

# Generate stats password once and store it
ruby_block 'generate_stats_password' do
  block do
    unless node['haproxy']['stats_password']
      node.normal['haproxy']['stats_password'] = SecureRandom.hex(16)
      node.save
    end
  end
  action :run
end

# Populate PostgreSQL nodes FQDN list from cluster_data resource
ruby_block 'populate_pgsql_cluster_data' do
  block do
    cluster_nodes = node.run_state['ppc_cluster_nodes']
    Chef::Log.info("DEBUG: cluster_nodes = #{cluster_nodes.inspect}")

    pg_nodes = cluster_nodes.select { |n| n['node_id'] =~ /psql/i }.map do |n|
      node_hostname = n['hostname']
      node_domain = n['domain']
      "#{node_hostname}.#{node_domain}"
    end

    node.run_state['pg_nodes'] = pg_nodes.sort()
    Chef::Log.info("PostgreSQL cluster nodes: #{pg_nodes.inspect}")
  end
  action :run
end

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
      output_dir node['haproxy']['certs_dir']
      cert_filename 'server.crt'
      key_filename 'server.key'
      ca_filename 'ca.crt'
      owner node['haproxy']['user']
      group node['haproxy']['group']
      mode '0600'
      action :create
    end
  else
    # Use ssl_certs resource for self-signed certificates
    ssl_certs 'ppc_cluster_ca' do
      ca_name 'PostgreSQL Patroni Cluster Root CA'
      output_dir node['haproxy']['certs_dir']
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
      owner node['haproxy']['user']
      group node['haproxy']['group']
      action :create_ca
    end

    # Generate Kafka server certificate with SANs
    ssl_certs 'haproxy_server_cert' do
      output_dir node['haproxy']['certs_dir']
      ca_node_id "etcd1"
      common_name "#{hostname}.#{domain}"
      san_dns ["#{hostname}.#{domain}"]
      san_ip []
      cert_name 'server'
      cert_validity_days 3650
      owner node['haproxy']['user']
      group node['haproxy']['group']
      action :generate_cert
    end
  end
end

# Create combined PEM file for HAProxy client certificate
if configure_ssl
  ruby_block 'create_haproxy_client_pem' do
    block do
      cert_file = "#{node['haproxy']['certs_dir']}/server.crt"
      key_file = "#{node['haproxy']['certs_dir']}/server.key"
      pem_file = "#{node['haproxy']['certs_dir']}/server.pem"

      if ::File.exist?(cert_file) && ::File.exist?(key_file)
        pem_content = ::File.read(cert_file) + ::File.read(key_file)
        ::File.write(pem_file, pem_content)
        ::File.chmod(0600, pem_file)
        Chef::Log.info("Created combined PEM file: #{pem_file}")
      else
        Chef::Log.warn("Certificate or key file not found for HAProxy")
      end
    end
    action :run
  end
end

# Generate HAProxy configuration
template node['haproxy']['config_file'] do
  source 'haproxy.cfg.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    stats_password: lazy { node['haproxy']['stats_password'] },
    configure_ssl: configure_ssl,
    postgresql_port: 5432,
    pg_nodes: lazy { node.run_state['pg_nodes'] },
    certs_dir: node['haproxy']['certs_dir']
  )
  action :create
  notifies :restart, 'service[haproxy]', :delayed
end

if node['platform_family'] == 'rhel'
  execute 'Open HAProxy ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=5432/tcp
    firewall-cmd --permanent --add-port=5433/tcp
    firewall-cmd --permanent --add-port=7000/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end

# Enable and start HAProxy
service 'haproxy' do
  action [:enable, :start]
end

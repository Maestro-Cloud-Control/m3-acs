#
# Cookbook:: postgresql_patroni_cluster_ha
# Recipe:: install_haproxy
#
# Installs and configures HAProxy for PostgreSQL load balancing
#

# Install HAProxy
case node['platform_family']
when 'debian', 'ubuntu'
  package 'haproxy' do
    action :install
  end
when 'rhel', 'fedora'
  package 'haproxy' do
    action :install
  end
end

# Get cluster configuration from metadata
unique_id = node['metadata']['postgresql_patroni_cluster_ha']['unique_id']
domain = node['metadata']['postgresql_patroni_cluster_ha']['domain']
use_pki_cert = node['metadata']['postgresql_patroni_cluster_ha']['use_pki_cert'] == 'true'
configure_ssl = node['metadata']['postgresql_patroni_cluster_ha']['configure_ssl'] == 'true'
postgresql_port = node['metadata']['postgresql_patroni_cluster_ha']['postgresql_port'] || '5432'
node_id = node['metadata']['postgresql_patroni_cluster_ha']['node_id']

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

# # Setup SSL certificates if enabled
# if configure_ssl
#   if !use_pki_cert
#     directory node['haproxy']['certs_dir'] do
#       owner node['haproxy']['user']
#       group node['haproxy']['group']
#       mode '0755'
#       recursive true
#       action :create
#     end

#     # Wait for certificate generation on etcd1 node and retrieve certificates
#     ruby_block 'Wait for certificate generation on etcd1 node...' do
#       block do
#         require 'chef/search/query'
#         query = Chef::Search::Query.new
#         tries = 0
#         cert_ready = nil
#         until cert_ready == 'true' || tries >= 60
#           search_result = query.search(:node, "metadata_postgresql_patroni_cluster_ha_unique_id:#{unique_id} AND metadata_postgresql_patroni_cluster_ha_node_id:etcd1 AND shared_cert_ready:true")
#           unless search_result.first.empty?
#             cert_ready = search_result.first.first['shared']['cert_ready']
#           end
#           Chef::Log.info("Waiting for certificate generation on etcd1 node... #{cert_ready}")
#           sleep 10
#           tries += 1
#         end

#         if cert_ready != 'true'
#           raise 'Certificate generation on etcd1 node timed out.'
#         end
        
#         Chef::Log.info("Certificate generation completed. Retrieving certificates from etcd1 node...")
#         etcd_node = search_result.first.first
#         node.normal['shared'] ||= {}
#         node.normal['shared']['root_ca_crt'] = etcd_node['shared']['root_ca_crt']
#         node.normal['shared']["#{node_id}_pem"] = etcd_node['shared']["#{node_id}_pem"]
#         node.normal['shared']['client_key'] = etcd_node['shared']['client_key']
#         node.normal['shared']['client_crt'] = etcd_node['shared']['client_crt']
#         node.save
#       end
#       action :run
#     end

#     # Create certificate files from shared attributes
#     file "#{node['haproxy']['certs_dir']}/rootCA.crt" do
#       content lazy { node['shared']['root_ca_crt'] }
#       owner node['haproxy']['user']
#       group node['haproxy']['group']
#       mode '0644'
#       action :create
#     end

#     file "#{node['haproxy']['certs_dir']}/haproxy.pem" do
#       content lazy { node['shared']["#{node_id}_pem"] }
#       owner node['haproxy']['user']
#       group node['haproxy']['group']
#       mode '0600'
#       action :create
#     end

#     Chef::Log.info("SSL certificates retrieved and configured for HAProxy node #{node_id}")
#   else
#     # Use Vault PKI for certificate management
#     vault_service_name = node['metadata']['postgresql_patroni_cluster_ha']['vault_service_name']
#     hostname = node['metadata']['postgresql_patroni_cluster_ha']['hostname'] + domain

#     ruby_block 'Retrieve Vault PKI credentials for HAProxy' do
#       block do
#         extend Eporch2::Helpers
#         vault_details = find_vault_pki_service(vault_service_name)
#         node.run_state['vault_pki_token'] = vault_details[:token]
#         node.run_state['vault_pki_url'] = vault_details[:url]
#         Chef::Log.info("Using Vault PKI server at #{vault_details[:url]}")
#       end
#       action :run
#     end

#     directory node['haproxy']['certs_dir'] do
#       owner node['haproxy']['user']
#       group node['haproxy']['group']
#       mode '0755'
#       recursive true
#       action :create
#     end

#     # Get all haproxy node hostnames for SANs
#     haproxy_nodes_sans = []
#     cluster_info['haproxy_nodes'].each do |haproxy_node|
#       haproxy_nodes_sans << "#{haproxy_node['node_id']}.#{domain}"
#     end
#     haproxy_nodes_sans << "postgresql.#{domain}"
#     haproxy_nodes_sans << "postgresql.internal.#{domain}"

#     # Retrieve HAProxy mTLS certificate from Vault PKI
#     vault_certificates "#{node_id}.#{domain}" do
#       certificate_type 'mtls'
#       fqdn "#{hostname}.#{domain}"
#       alt_names ["#{hostname}.#{domain}"]
#       pki_server_uri lazy { node.run_state['vault_pki_url'] }
#       access_token lazy { node.run_state['vault_pki_token'] }
#       output_dir node['haproxy']['certs_dir']
#       cert_filename 'server.crt'
#       key_filename 'server.key'
#       ca_filename 'rootCA.crt'
#       owner node['haproxy']['user']
#       group node['haproxy']['group']
#       mode '0600'
#       ttl '8760h'
#       action :create
#     end

#     # HAProxy requires combined cert+key in PEM format
#     file "#{node['haproxy']['certs_dir']}/haproxy.pem" do
#       content lazy {
#         cert = ::File.read("#{node['haproxy']['certs_dir']}/server.crt")
#         key = ::File.read("#{node['haproxy']['certs_dir']}/server.key")
#         "#{key}\n#{cert}"
#       }
#       owner node['haproxy']['user']
#       group node['haproxy']['group']
#       mode '0600'
#       action :create
#     end

#     Chef::Log.info("SSL certificates from Vault PKI configured for HAProxy node #{node_id}")
#   end

#   file "#{node['haproxy']['certs_dir']}/client.key" do
#     content lazy { node['shared']['client_key'] }
#     owner node['haproxy']['user']
#     group node['haproxy']['group']
#     mode '0600'
#     action :create
#   end

#   file "#{node['haproxy']['certs_dir']}/client.crt" do
#     content lazy { node['shared']['client_crt'] }
#     owner node['haproxy']['user']
#     group node['haproxy']['group']
#     mode '0644'
#     action :create
#   end

#   Chef::Log.info("SSL certificates retrieved and configured for HAProxy")
# end

pg_nodes = cluster_info['psql_nodes']

directory '/run/haproxy' do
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

# Generate HAProxy configuration
template node['haproxy']['config_file'] do
  source 'haproxy.cfg.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    stats_password: lazy { node['haproxy']['stats_password'] },
    configure_ssl: configure_ssl,
    postgresql_port: postgresql_port,
    pg_nodes: pg_nodes,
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

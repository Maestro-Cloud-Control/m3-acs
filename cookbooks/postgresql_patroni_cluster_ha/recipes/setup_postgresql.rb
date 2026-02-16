#
# Cookbook:: postgresql_patroni_cluster_ha
# Recipe:: install_postgresql
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Create postgres group
group node['postgresql']['group'] do
  system true
  action :create
end

# Create postgres user
user node['postgresql']['user'] do
  comment 'PostgreSQL Server'
  group node['postgresql']['group']
  system true
  shell '/bin/bash'
  home node['postgresql']['pgsql_dir']
  action :create
end

directory node['postgresql']['log_directory'] do
  owner node['postgresql']['user']
  group node['postgresql']['group']
  mode '0755'
  recursive true
  action :create
end

if node['metadata']['postgresql_patroni_cluster_ha']['add_data_volume'] == 'true'
  mount_path node['postgresql']['pgsql_dir'] do
    device node['postgresql']['data_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['postgresql']['user']
    group node['postgresql']['group']
    action :mount
  end

  mount_path node['postgresql']['wal_dir'] do
    device node['postgresql']['wal_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['postgresql']['user']
    group node['postgresql']['group']
    success_attribute true
    action :mount
  end
end

case node['platform_family']
  when 'rhel', 'fedora'
    # Add PostgreSQL 14 repository
  yum_repository 'PostgreSQL 14' do
    repositoryid 'pgdg14'
    description 'PostgreSQL 14 Repository'
    baseurl 'https://download.postgresql.org/pub/repos/yum/14/redhat/rhel-$releasever-$basearch'
    gpgcheck true
    gpgkey 'https://download.postgresql.org/pub/repos/yum/keys/PGDG-RPM-GPG-KEY-RHEL'
    enabled true
    action :create
  end

  # Disable the default PostgreSQL module (RHEL/CentOS AppStream)
  execute 'disable PostgreSQL module' do
    command 'dnf module disable -y postgresql'
    not_if 'dnf module list postgresql | grep -q disabled'
    ignore_failure true
    live_stream true
  end

  remote_file '/tmp/libicu.rpm' do
    source node['postgresql']['libicu_url']
    action :create
  end

  dnf_package 'libicu' do
    source '/tmp/libicu.rpm'
    action :install
  end

  # Install PostgreSQL server and client
  package ['postgresql14-server', 'postgresql14', 'postgresql14-contrib', 'postgresql14-libs'] do
    action :install
  end

when 'debian', 'ubuntu'
  apt_update 'update' do
    action :update
  end

  # Create config directory to prevent auto-initialization during package install
  directory '/etc/postgresql-common/' do
    owner 'root'
    group 'root'
    mode '0755'
    recursive true
    action :create
  end

  # Prevent automatic cluster initialization
  file '/etc/postgresql-common/createcluster.conf' do
    content "create_main_cluster = off\n"
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end

  package %w(postgresql-14 postgresql-client-14) do
    action :install
  end
end

# Get cluster configuration from metadata
unique_id = node['metadata']['postgresql_patroni_cluster_ha']['unique_id']
node_id = node['metadata']['postgresql_patroni_cluster_ha']['node_id']
hostname = node['metadata']['postgresql_patroni_cluster_ha']['hostname']
domain = node['metadata']['postgresql_patroni_cluster_ha']['domain']
configure_ssl = node['metadata']['postgresql_patroni_cluster_ha']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['postgresql_patroni_cluster_ha']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['postgresql_patroni_cluster_ha']['vault_service_name']
# Wait for all cluster nodes
cluster_info = wait_for_patroni_cluster_nodes(unique_id, domain)
store_patroni_cluster_info(cluster_info)

# Add /etc/hosts entries for all cluster nodes (DNS names)
execute 'Add patroni cluster hosts' do
  command lazy {
    hosts_entries = build_patroni_hosts_entries(cluster_info)
    "echo '# PostgreSQL Patroni Cluster nodes' >> /etc/hosts && echo '#{hosts_entries}' >> /etc/hosts"
  }
  not_if { ::File.read('/etc/hosts').include?('PostgreSQL Patroni Cluster nodes') || use_pki_cert }
  action :run
end

# Setup SSL certificates for PostgreSQL if enabled
if configure_ssl
  if !use_pki_cert
    directory node['postgresql']['certs_dir'] do
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0755'
      recursive true
      action :create
    end

    # Wait for certificate generation on etcd1 node and retrieve certificates
    ruby_block 'Wait for certificate generation on etcd1 node...' do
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
          Chef::Log.info("Waiting for certificate generation on etcd1 node... #{cert_ready}")
          sleep 10
          tries += 1
        end

        if cert_ready != 'true'
          raise 'Certificate generation on etcd1 node timed out.'
        end
        
        Chef::Log.info("Certificate generation completed. Retrieving certificates from etcd node...")
        etcd_node = search_result.first.first
        node.normal['shared'] ||= {}
        node.normal['shared']['root_ca_crt'] = etcd_node['shared']['root_ca_crt']
        node.normal['shared']["#{node_id}_server_key"] = etcd_node['shared']["#{node_id}_server_key"]
        node.normal['shared']["#{node_id}_server_crt"] = etcd_node['shared']["#{node_id}_server_crt"]
        node.normal['shared']['client_key'] = etcd_node['shared']['client_key']
        node.normal['shared']['client_crt'] = etcd_node['shared']['client_crt']
        node.save
      end
      action :run
    end

    # Create certificate files from shared attributes
    file "#{node['postgresql']['certs_dir']}/rootCA.crt" do
      content lazy { node['shared']['root_ca_crt'] }
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0644'
      action :create
    end

    file "#{node['postgresql']['certs_dir']}/server.key" do
      content lazy { node['shared']["#{node_id}_server_key"] }
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0600'
      action :create
    end

    file "#{node['postgresql']['certs_dir']}/server.crt" do
      content lazy { node['shared']["#{node_id}_server_crt"] }
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0644'
      action :create
    end

    file "#{node['postgresql']['certs_dir']}/client.key" do
      content lazy { node['shared']['client_key'] }
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0600'
      action :create
    end

    file "#{node['postgresql']['certs_dir']}/client.crt" do
      content lazy { node['shared']['client_crt'] }
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0644'
      action :create
    end

    Chef::Log.info("SSL certificates retrieved and configured for PostgreSQL node #{node_id}")
  else
    # Use Vault PKI for certificate management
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

    directory node['postgresql']['certs_dir'] + "/replicator" do
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0755'
      recursive true
      action :create
    end

    # # Get all node hostnames for SANs
    # cluster_nodes = []
    # ['db1', 'db2', 'db3'].each do |db_node_id|
    #   cluster_nodes << "#{db_node_id}.#{domain}"
    # end
    # cluster_nodes << "postgresql.#{domain}"
    # cluster_nodes << "postgresql.internal.#{domain}"

    # Get all HAProxy node hostnames for SANs
    cluster_nodes = []
    ruby_block 'Get HAProxy nodes for SANs' do
      block do
        require 'chef/search/query'
        query = Chef::Search::Query.new
        search_result = query.search(:node, "metadata_postgresql_patroni_cluster_ha_unique_id:#{unique_id} AND metadata_postgresql_patroni_cluster_ha_node_id:haproxy*")
        unless search_result.first.empty?
          search_result.first.each do |haproxy_node|
            haproxy_hostname = haproxy_node['metadata']['postgresql_patroni_cluster_ha']['hostname']
            cluster_nodes << "#{haproxy_hostname}.#{domain}" if haproxy_hostname
          end
        end
        node.run_state['haproxy_cluster_nodes'] = cluster_nodes
      end
      action :run
    end

    # Retrieve PostgreSQL mTLS certificate from Vault PKI
    vault_certificates "postgresql-server#{node_id}.#{domain}" do
      certificate_type 'mtls'
      # fqdn "#{hostname}.#{domain}"
      disable_common_name true
      alt_names lazy { ["#{hostname}.#{domain}", "patroni", "replicator", "postgres", "localhost"] + node.run_state['haproxy_cluster_nodes'] }
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      output_dir node['postgresql']['certs_dir']
      cert_filename 'server.crt'
      key_filename 'server.key'
      ca_filename 'rootCA.crt'
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0600'
      action :create
    end

    # Retrieve PostgreSQL mTLS certificate from Vault PKI
    vault_certificates "postgresql-replication-#{node_id}.#{domain}" do
      certificate_type 'mtls'
      fqdn "replicator"
      alt_names ["replicator"]
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      output_dir node['postgresql']['certs_dir'] + "/replicator"
      cert_filename 'server.crt'
      key_filename 'server.key'
      ca_filename 'rootCA.crt'
      owner node['postgresql']['user']
      group node['postgresql']['group']
      mode '0600'
      action :create
    end

    Chef::Log.info("SSL certificates from Vault PKI configured for PostgreSQL node #{node_id}")
  end
end

if node['platform_family'] == 'rhel'
  postgresql_port = node['metadata']['postgresql_patroni_cluster_ha']['postgresql_port'] || '5432'
  execute 'Open PostgreSQL port in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=#{postgresql_port}/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end


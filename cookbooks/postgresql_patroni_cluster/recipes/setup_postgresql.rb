#
# Cookbook:: postgresql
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

if node['metadata']['postgresql_patroni_cluster']['add_data_volume'] == 'true'
  mount_path node['postgresql']['pgsql_dir'] do
    device '/dev/nvme1n1'
    fstype 'ext4'
    mount_options 'defaults'
    owner node['postgresql']['user']
    group node['postgresql']['group']
    action :mount
  end

  mount_path node['postgresql']['wal_dir'] do
    device '/dev/nvme2n1'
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
  package ['postgresql-server', 'postgresql'] do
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
unique_id = node['metadata']['postgresql_patroni_cluster']['unique_id']
domain = node['metadata']['postgresql_patroni_cluster']['domain']
configure_ssl = node['metadata']['postgresql_patroni_cluster']['configure_ssl'] == 'true'
node_id = node['metadata']['postgresql_patroni_cluster']['node_id']

# Wait for all cluster nodes and get etcd IP
cluster_info = wait_for_patroni_cluster_nodes(unique_id, domain)
store_patroni_cluster_info(cluster_info)
etcd_ip = cluster_info['etcd']['ipaddress']

# Add /etc/hosts entries for all cluster nodes (DNS names)
execute 'Add patroni cluster hosts' do
  command lazy {
    hosts_entries = build_patroni_hosts_entries(cluster_info)
    "echo '# PostgreSQL Patroni Cluster nodes' >> /etc/hosts && echo '#{hosts_entries}' >> /etc/hosts"
  }
  not_if { ::File.read('/etc/hosts').include?('PostgreSQL Patroni Cluster nodes') }
  action :run
end

# Setup SSL certificates for PostgreSQL if enabled
if configure_ssl
  directory node['postgresql']['certs_dir'] do
    owner node['postgresql']['user']
    group node['postgresql']['group']
    mode '0755'
    recursive true
    action :create
  end

  # Wait for certificate generation on etcd node and retrieve certificates
  ruby_block 'Wait for certificate generation on etcd node...' do
    block do
      require 'chef/search/query'
      query = Chef::Search::Query.new
      tries = 0
      cert_ready = nil
      until cert_ready == 'true' || tries >= 60
        search_result = query.search(:node, "metadata_postgresql_patroni_cluster_unique_id:#{unique_id} AND metadata_postgresql_patroni_cluster_node_id:etcd AND shared_cert_ready:true")
        unless search_result.first.empty?
          cert_ready = search_result.first.first['shared']['cert_ready']
        end
        Chef::Log.info("Waiting for certificate generation on etcd node... #{cert_ready}")
        sleep 10
        tries += 1
      end

      if cert_ready != 'true'
        raise 'Certificate generation on etcd node timed out.'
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
end

if node['platform_family'] == 'rhel'
  postgresql_port = node['metadata']['postgresql_patroni_cluster']['postgresql_port'] || '5432'
  execute 'Open PostgreSQL port in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=#{postgresql_port}/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end


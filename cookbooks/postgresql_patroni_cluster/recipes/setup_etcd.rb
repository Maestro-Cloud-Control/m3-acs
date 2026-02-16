#
# Cookbook:: postgresql_patroni_cluster
# Recipe:: install_etcd
#
# Installs etcd for PostgreSQL Patroni cluster
#


etcd_version = node['etcd']['version']

unique_id = node['metadata']['postgresql_patroni_cluster']['unique_id']
domain = node['metadata']['postgresql_patroni_cluster']['domain']
configure_ssl = node['metadata']['postgresql_patroni_cluster']['configure_ssl'] == 'true'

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
  not_if { ::File.read('/etc/hosts').include?('PostgreSQL Patroni Cluster nodes') }
  action :run
end

# Setup SSL certificates if enabled
if configure_ssl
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
      
      # Store HAProxy certificate
      node.normal['shared']['haproxy_pem'] = ::File.read("#{node['etcd']['certs_dir']}/haproxy/haproxy.pem")
      
      # Store client certificates
      node.normal['shared']['client_key'] = ::File.read("#{node['etcd']['certs_dir']}/client/client.key")
      node.normal['shared']['client_crt'] = ::File.read("#{node['etcd']['certs_dir']}/client/client.crt")
      
      node.normal['shared']['cert_ready'] = 'true'
      node.save
      
      Chef::Log.info("Stored all cluster certificates in node attributes for distribution")
    end
    only_if { ::File.exist?("#{node['etcd']['certs_dir']}/rootCA.crt") }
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
    etcd_name: 'etcd',
    etcd_data_dir: node['etcd']['data_dir'],
    etcd_listen_client_urls: configure_ssl ? 'https://0.0.0.0:2379' : 'http://0.0.0.0:2379',
    etcd_advertise_client_urls: configure_ssl ? "https://etcd.#{domain}:2379" : "http://etcd.#{domain}:2379",
    certs_dir: "#{node['etcd']['certs_dir']}/etcd"
  )
  notifies :run, 'execute[systemd-reload]', :immediately
  notifies :restart, 'service[etcd]', :delayed
end

execute 'systemd-reload' do
  command 'systemctl daemon-reload'
  action :nothing
end

# Enable and start etcd service
service 'etcd' do
  action [:enable, :start]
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

Chef::Log.info("etcd #{etcd_version} installed and configured successfully")
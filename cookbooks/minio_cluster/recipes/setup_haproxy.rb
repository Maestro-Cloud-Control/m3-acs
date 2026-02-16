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
unique_id = node['metadata']['minio_cluster']['unique_id']
node_id = node['metadata']['minio_cluster']['node_id']
domain = node['metadata']['minio_cluster']['domain']
use_pki_cert = node['metadata']['minio_cluster']['use_pki_cert'] == 'true'
configure_ssl = node['metadata']['minio_cluster']['configure_ssl'] == 'true'
api_port = node['metadata']['minio_cluster']['api_port'] || '9000'
console_port = node['metadata']['minio_cluster']['console_port'] || '9001'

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
      semanage port -a -t http_port_t -p tcp #{api_port};
      semanage port -a -t http_port_t -p tcp #{console_port};
      semanage port -a -t http_port_t -p tcp 7000;
      setsebool -P haproxy_connect_any 1
    EOH
    action :run
  end

  execute 'Open HAProxy ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=#{api_port}/tcp
    firewall-cmd --permanent --add-port=#{console_port}/tcp
    firewall-cmd --permanent --add-port=7000/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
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
  variables lazy {
    {
      stats_password: node['haproxy']['stats_password'],
      api_port: api_port,
      console_port: console_port,
      minio_nodes: node.run_state['minio_cluster_nodes']
    }
  }
  action :create
  notifies :restart, 'service[haproxy]', :delayed
end

# Enable and start HAProxy
service 'haproxy' do
  action [:enable, :start]
end

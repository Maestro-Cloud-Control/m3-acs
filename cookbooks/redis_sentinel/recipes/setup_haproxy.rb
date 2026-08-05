#
# Cookbook:: redis_sentinel
# Recipe:: setup_haproxy
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Install HAProxy
package 'haproxy' do
  action :install
end

# Get cluster configuration from metadata
unique_id = node['metadata']['redis_sentinel']['unique_id']
configure_ssl = node['metadata']['redis_sentinel']['configure_ssl'] == 'true'
base_port = (node['metadata']['redis_sentinel']['port'] || 6379).to_i
port = configure_ssl ? base_port + 1 : base_port
base_sentinel_port = "2#{base_port}".to_i
sentinel_port = configure_ssl ? base_sentinel_port + 1 : base_sentinel_port
auth_password = node['metadata']['redis_sentinel']['auth_password']

directory '/run/haproxy' do
  owner node['haproxy']['user']
  group node['haproxy']['group']
  mode '0700'
  action :create
end

if node['platform_family'] == 'rhel'
  execute 'set haproxy service capabilities' do
    command <<-EOH
      setcap cap_net_bind_service=+ep /usr/sbin/haproxy
      semanage port -a -t redis_port_t -p tcp #{base_port} || true
      semanage port -a -t redis_port_t -p tcp #{port} || true
      semanage port -a -t redis_port_t -p tcp #{base_sentinel_port} || true
      semanage port -a -t redis_port_t -p tcp #{sentinel_port} || true
      semanage port -a -t http_port_t -p tcp 7000 || true
      setsebool -P haproxy_connect_any 1
    EOH
    action :run
  end

  execute 'Open HAProxy ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=#{port}/tcp
    firewall-cmd --permanent --add-port=#{sentinel_port}/tcp
    firewall-cmd --permanent --add-port=#{base_port}/tcp
    firewall-cmd --permanent --add-port=#{base_sentinel_port}/tcp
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
      port: port,
      sentinel_port: sentinel_port,
      configure_ssl: configure_ssl,
      auth_password: auth_password,
      redis_nodes: node.run_state['redis_cluster_nodes'] || []
    }
  }
  action :create
  notifies :restart, 'service[haproxy]', :delayed
end

# Enable and start HAProxy
service 'haproxy' do
  action [:enable, :start]
end

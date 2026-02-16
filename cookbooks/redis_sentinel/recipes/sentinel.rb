#
# Cookbook:: redis_sentinel
# Recipe:: sentinel
#
# Copyright:: 2025, The Authors, All Rights Reserved.
# Redis Sentinel Configuration

# Handle configure_ssl from both master and replica metadata sources
configure_ssl = node['metadata']['redis_sentinel']['configure_ssl'] == 'true'
port = node['metadata']['redis_sentinel']['port']
domain = node['metadata']['redis_sentinel']['domain']
unique_id = node['metadata']['redis_sentinel']['unique_id']
node_id = node['metadata']['redis_sentinel']['node_id']

# Find master node IP address
ruby_block 'Resolve master node IP' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    tries = 0
    master_node = nil
    until master_node || tries >= 60
      search_result = query.search(:node, "metadata_redis_sentinel_unique_id:#{unique_id} AND metadata_redis_sentinel_node_id:1")
      master_node = search_result.first.first unless search_result.first.empty?
      Chef::Log.info("Waiting for master node... #{master_node ? 'found' : 'not found'}")
      sleep 10 unless master_node
      tries += 1
    end

    if master_node
      node.run_state['master_ip'] = master_node['ipaddress']
      Chef::Log.info("Master node IP resolved: #{node.run_state['master_ip']}")
    else
      raise 'Master node not found in Chef search'
    end
  end
  action :run
end

package 'redis-sentinel' do
  action :install
  only_if { node['platform_family'] == 'debian' }
end

# Create sentinel service
service 'redis-sentinel' do
  action [:enable, :start]
  supports restart: true, reload: true, status: true
  ignore_failure true
end

if node['platform_family'] == 'rhel'
  sentinel_port = "2#{port.to_i}"
  execute 'Open ports in firewall for Sentinel' do
    command lazy {
      ports = [sentinel_port]
      ports << (sentinel_port.to_i + 1) if configure_ssl
      <<-EOF
      firewall-cmd --permanent --add-port=#{ports.join('/tcp --add-port=')}/tcp
      firewall-cmd --reload
      EOF
    }
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end

  execute 'Add Sentinel port to SEmanage' do
    command lazy {
      if configure_ssl
        "semanage port -a -t redis_port_t -p tcp #{sentinel_port}; semanage port -a -t redis_port_t -p tcp #{sentinel_port.to_i + 1}"
      else
        "semanage port -a -t redis_port_t -p tcp #{sentinel_port} || true"
      end
    }
    action :run
  end
end

file "#{node['redis_sentinel']['config_dir']}/.sentinel.conf.created" do
  content 'Sentinel configuration created'
  owner 'redis'
  group 'redis'
  mode '0644'
  action :nothing
end

# Create sentinel configuration file
template "#{node['redis_sentinel']['config_dir']}/sentinel.conf" do
  source 'sentinel.conf.erb'
  owner 'redis'
  group 'redis'
  mode '0640'
  variables(
    sentinel_port: "2#{port}",
    auth_pass: node['metadata']['redis_sentinel']['auth_password'],
    master_name: node['redis_sentinel']['master_name'],
    master_ip: lazy { configure_ssl ? "redis1.#{domain}" : node.run_state['master_ip'] },
    master_port: configure_ssl ? port.to_i + 1 : port,
    quorum: node['redis_sentinel']['quorum'],
    down_after_milliseconds: node['redis_sentinel']['down_after_milliseconds'],
    parallel_syncs: node['redis_sentinel']['parallel_syncs'],
    failover_timeout: node['redis_sentinel']['failover_timeout'],
    ssl_enabled: configure_ssl,
    tls_port: configure_ssl ? "2#{port.to_i + 1}" : nil,
    tls_cert_file: configure_ssl ? "#{node['redis_sentinel']['config_dir']}/ssl/server.crt" : nil,
    tls_key_file: configure_ssl ? "#{node['redis_sentinel']['config_dir']}/ssl/server.key" : nil,
    tls_ca_cert_file: configure_ssl ? "#{node['redis_sentinel']['config_dir']}/ssl/ca.crt" : nil,
    tls_protocols: configure_ssl ? node['redis_sentinel']['tls_protocols'] : nil,
    tls_ciphers: configure_ssl ? node['redis_sentinel']['tls_ciphers'] : nil
  )
  not_if { ::File.exist?("#{node['redis_sentinel']['config_dir']}/.sentinel.conf.created") }
  notifies :create, "file[#{node['redis_sentinel']['config_dir']}/.sentinel.conf.created]", :immediately
  notifies :restart, 'service[redis-sentinel]', :delayed
end

log 'Redis Sentinel configured' do
  message lazy { "Redis Sentinel configured on #{node['ipaddress']}, monitoring master at #{configure_ssl ? "redis1.#{domain}" : node.run_state['master_ip']}:#{port}" }
  level :info
end

service 'redis-sentinel' do
  action [:enable, :start]
end

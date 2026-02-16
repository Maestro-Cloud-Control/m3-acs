#
# Cookbook:: redis
# Recipe:: configure_redis
#
# Copyright:: 2025, All Rights Reserved.

domain = node['metadata']['redis']['domain']
configure_ssl = node['metadata']['redis']['configure_ssl'] == 'true'
service_port = node['metadata']['redis']['port']

if node['metadata']['redis']['add_data_volume'] == 'true'
  mount_path node['redis']['data_dir'] do
    device node['redis']['data_volume_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner 'redis'
    group 'redis'
    action :mount
  end
end

directory node['redis']['data_dir'] do
  owner 'redis'
  group 'redis'
  mode '0700'
  recursive true
  action :create
end

if node['platform_family'] == 'rhel'
  execute 'Open Redis ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=#{service_port}/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end

if configure_ssl
  execute 'Add Redis domain to hosts file' do
    command "echo '#{node['ipaddress']} redis.#{domain}' >> /etc/hosts"
    not_if "grep -q 'redis.#{domain}' /etc/hosts"
  end

  redis_certs node['redis']['config_dir'] do
    certs_dir node['redis']['ssl_dir']
    server_common_name 'Redis Server Certificate'
    client_common_name 'Redis Client Certificate'
    owner 'redis'
    group 'redis'
    ca_common_name 'Redis Root CA'
    domain 'redis.service.example.com'
    san_dns [node['fqdn'], "redis.#{domain}"]
    sensitive true
    action [:create, :organize]
    not_if { ::File.exist?("#{node['redis']['ssl_dir']}/private.key") || ::File.exist?("#{node['redis']['ssl_dir']}/public.crt") || ::File.exist?("#{node['redis']['ssl_dir']}/CAs/public.crt") }
  end
end

service node['redis']['service_name'] do
  supports status: true, restart: true, reload: true
  action [:enable, :stop]
  ignore_failure true
end

template "#{node['redis']['config_dir']}/redis.conf" do
  source 'redis.conf.erb'
  owner 'redis'
  group 'redis'
  mode '0640'
  variables(
    bind_address: node['redis']['bind'],
    port: configure_ssl ? 0 : service_port,
    auth_password: node['metadata']['redis']['admin_password'],
    logfile: "#{node['redis']['log_dir']}/redis-server.log",
    work_dir: node['redis']['data_dir'],
    maxmemory: node['redis']['maxmemory'],
    maxmemory_policy: node['redis']['maxmemory_policy'],
    configure_ssl: configure_ssl,
    tls_port: configure_ssl ? service_port : nil,
    tls_cert_file: configure_ssl ? "#{node['redis']['ssl_dir']}/public.crt" : nil,
    tls_key_file: configure_ssl ? "#{node['redis']['ssl_dir']}/private.key" : nil,
    tls_ca_cert_file: configure_ssl ? "#{node['redis']['ssl_dir']}/CAs/public.crt" : nil,
    tls_protocols: configure_ssl ? node['redis']['tls_protocols'] : nil,
    tls_ciphers: configure_ssl ? node['redis']['tls_ciphers'] : nil
  )
end

service node['redis']['service_name'] do
  action :restart
end
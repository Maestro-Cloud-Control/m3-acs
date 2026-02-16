prometheus_version = node['prometheus']['version']
prometheus_user    = node['prometheus']['user']
prometheus_group   = node['prometheus']['group']
prometheus_url     = node['prometheus']['url']
prometheus_tar     = node['prometheus']['tar']
prometheus_dir     = "/tmp/prometheus-#{prometheus_version}.linux-amd64"
ssl_enabled = node['metadata']['prometheus']['configure_ssl'] == 'true'
domain = node['metadata']['prometheus']['domain']
use_pki_cert = node['metadata']['prometheus']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['prometheus']['vault_service_name']

# 1. Create user and group
user prometheus_user do
  system true
  shell '/bin/false'
  manage_home false
end

group prometheus_group do
  members prometheus_user
  append true
end

# 2. Create directories
['/etc/prometheus', '/etc/prometheus/rules', '/var/lib/prometheus'].each do |dir|
  directory dir do
    owner prometheus_user
    group prometheus_group
    mode '0755'
    recursive true
    action :create
  end
end

# 3. Download Prometheus tarball
remote_file prometheus_tar do
  source prometheus_url
  mode '0644'
  action :create
end

# 4. Extract tarball
execute 'extract_prometheus' do
  command "tar xvf #{prometheus_tar} -C /tmp"
  not_if { ::File.exist?("#{prometheus_dir}/prometheus") }
end

# 5. Move binaries
%w(prometheus promtool).each do |bin|
  execute "move_#{bin}" do
    command "mv #{prometheus_dir}/#{bin} /usr/local/bin/"
    not_if { ::File.exist?("/usr/local/bin/#{bin}") }
  end

  file "/usr/local/bin/#{bin}" do
    owner prometheus_user
    group prometheus_group
    mode '0755'
  end
end

# 6. Move consoles and config
%w(consoles console_libraries).each do |item|
  execute "move_#{item}" do
    command "mv #{prometheus_dir}/#{item} /etc/prometheus/"
    not_if { ::File.exist?("/etc/prometheus/#{item}") }
    only_if { ::File.exist?("#{prometheus_dir}/#{item}") }
  end
end

# 7. Set ownership for /etc/prometheus and /var/lib/prometheus
execute 'chown_prometheus_etc' do
  command "chown -R #{prometheus_user}:#{prometheus_group} /etc/prometheus"
end

execute 'chown_prometheus_var' do
  command "chown -R #{prometheus_user}:#{prometheus_group} /var/lib/prometheus"
end

# 7. Create prometheus.yml configuration file
template '/etc/prometheus/prometheus.yml' do
  source 'prometheus.yml.erb'
  owner prometheus_user
  group prometheus_group
  mode '0644'
  action :create_if_missing
end

# 7.5. Copy rule files from cookbook to /etc/prometheus/rules
remote_directory '/etc/prometheus/rules' do
  source 'rules'
  owner prometheus_user
  group prometheus_group
  mode '0755'
  files_mode '0644'
  action :create
end

# Install development tools needed for native gem compilation
case node['platform_family']
when 'rhel', 'fedora'
  package ['gcc', 'gcc-c++', 'make', 'ruby-devel'] do
    action :install
    compile_time true
  end
when 'debian', 'ubuntu'
  package ['gcc', 'g++', 'make', 'ruby-dev'] do
    action :install
    compile_time true
  end
end

chef_gem 'bcrypt' do
  compile_time true
end
require 'bcrypt'

bcrypt_password = BCrypt::Password.create(node['metadata']['prometheus']['webui_password'])

template '/etc/prometheus/web-config.yml' do  
    source 'web-config.yml.erb'
    owner prometheus_user
    group prometheus_group
    mode '0600'
    sensitive true
    action :create
    variables(
        :user => "#{node['prometheus']['ui_user']}",
        :password => bcrypt_password
    )
    notifies :restart, 'service[prometheus]', :delayed
end

# 8. Create systemd unit file
file '/etc/systemd/system/prometheus.service' do
  content <<-EOF
[Unit]
Description=Prometheus
Wants=network-online.target
After=network-online.target

[Service]
User=#{prometheus_user}
Group=#{prometheus_group}
Type=simple
ExecStart=/usr/local/bin/prometheus \\
  --config.file=/etc/prometheus/prometheus.yml \\
  --storage.tsdb.path=/var/lib/prometheus/ \\
  --web.config.file=/etc/prometheus/web-config.yml \\
  --web.enable-remote-write-receiver \\
  --web.console.templates=/etc/prometheus/consoles \\
  --web.console.libraries=/etc/prometheus/console_libraries

[Install]
WantedBy=multi-user.target
  EOF
  mode '0644'
  notifies :run, 'execute[systemctl_daemon_reload]', :immediately
end

execute 'systemctl_daemon_reload' do
  command 'systemctl daemon-reload'
  action :nothing
end

# 9. Enable and start Prometheus
service 'prometheus' do
  action [:enable, :start]
end

if ssl_enabled && use_pki_cert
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

  directory node['prometheus']['ssl_dir'] do  
    owner prometheus_user
    group prometheus_group
    mode '0755'
    recursive true
    action :create
  end

  # Retrieve MinIO Let's Encrypt certificate from Vault KV
  vault_certificates domain do
    certificate_type 'letsencrypt'
    pki_server_uri lazy { node.run_state['vault_pki_url'] }
    access_token lazy { node.run_state['vault_pki_token'] }
    kv_secret_path "*.#{domain.split('.', 2)[1]}"
    output_dir node['prometheus']['ssl_dir']
    cert_filename 'server.crt'
    key_filename 'server.key'
    ca_filename 'ca.crt'
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end
end
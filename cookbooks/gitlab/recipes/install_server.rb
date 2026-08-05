# Cookbook:: gitlab
# Recipe:: install_server 

hostname = node['metadata']['gitlab']['hostname']
domain = node['metadata']['gitlab']['domain']
configure_ssl = node['metadata']['gitlab']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['gitlab']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['gitlab']['vault_service_name']

group 'git' do
  system true
  action :create
end

user 'git' do
  group 'git'
  home '/var/opt/gitlab'
  shell '/bin/sh'
  system true
  action :create
end

if node['metadata']['gitlab']['add_data_volume'] == 'true'
  mount_path node['gitlab']['data_dir'] do
    device node['gitlab']['add_data_volume_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner 'git'
    group 'git'
    action :mount
  end
else
  directory node['gitlab']['data_dir'] do
    owner 'git'
    group 'git'
    mode '0700'
    action :create
    recursive true
  end
end

execute 'github-exec-script' do
  command "curl -s #{node['gitlab']['script_url']} | sudo bash"
  live_stream true
  action :run
end

# Re-import GitLab GPG key after repo setup to handle key rotations
# This fixes "Bad GPG signature" errors when GitLab rotates their signing key
if node['platform_family'] == 'rhel'
  execute 'refresh gitlab repo gpg key' do
    command 'rpm --import https://packages.gitlab.com/gpg.key'
    live_stream false
    action :run
  end
end

case node['platform_family']
when 'debian', 'ubuntu'
  execute 'ufw allow ports' do
    command <<-EOF
      ufw allow 22/tcp
      ufw allow 80/tcp
      ufw allow 443/tcp
      ufw enable
    EOF
    live_stream true
    only_if 'which ufw'
  end

  execute 'install gitlab' do
    command "GITLAB_ROOT_PASSWORD='#{node['metadata']['gitlab']['admin_password']}' apt install gitlab-ce -y"
    environment ({ 'GITLAB_ROOT_PASSWORD' => node['metadata']['gitlab']['admin_password'] })
    live_stream true
    action :run
    not_if { ::Dir.exist?('/etc/gitlab') }
  end
when 'rhel'
  execute 'ufw allow ports' do
    command <<-EOF
      firewall-cmd --permanent --add-service=http
      firewall-cmd --permanent --add-service=https
      firewall-cmd --permanent --add-service=ssh
      systemctl reload firewalld
    EOF
    live_stream true
    only_if 'which firewall-cmd'
  end

  execute 'install gitlab' do
    command "GITLAB_ROOT_PASSWORD='#{node['metadata']['gitlab']['admin_password']}' dnf install gitlab-ce -y"
    environment ({ 'GITLAB_ROOT_PASSWORD' => node['metadata']['gitlab']['admin_password'] })
    live_stream true
    action :run
    not_if { ::Dir.exist?('/etc/gitlab') }
  end
else
  log 'This OS is not supported by this recipe.' do
    level :error
  end
end

service_dns = "#{node['metadata']['gitlab']['hostname']}.#{node['metadata']['gitlab']['domain']}" || node['metadata']['common']['fqdn']

execute 'sed gitlab ssl configuration' do
  command <<-EOF
    sed -i 's|^external_url .*|external_url "https://#{service_dns}"|' /etc/gitlab/gitlab.rb
    echo "nginx['redirect_http_to_https'] = true" >> /etc/gitlab/gitlab.rb
    echo "letsencrypt['enable'] = false" >> /etc/gitlab/gitlab.rb
  EOF
  action :run
  only_if { node['metadata']['gitlab']['configure_ssl'] == 'true' }
end

# Create SSL directory for GitLab
directory '/etc/gitlab/ssl' do
  owner 'root'
  group 'root'
  mode '0755'
  recursive true
  action :create
  only_if { node['metadata']['gitlab']['configure_ssl'] == 'true' }
end

if configure_ssl
  if use_pki_cert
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

    # Retrieve GitLab SSL certificate from Vault KV
    vault_certificates service_dns do
      certificate_type 'external'
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      kv_secret_path "*.#{domain}"
      output_dir '/etc/gitlab/ssl'
      cert_filename "#{service_dns}.crt"
      key_filename "#{service_dns}.key"
      ca_filename 'ca.crt'
      owner 'root'
      group 'root'
      mode '0644'
      action :create
      notifies :run, 'execute[reload nginx to apply SSL configuration]', :immediately
    end
  else
    # Generate SSL certificate with single OpenSSL command
    execute 'generate gitlab ssl certificate' do
      command <<-EOH
        openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
          -keyout /etc/gitlab/ssl/#{service_dns}.key \
          -out /etc/gitlab/ssl/#{service_dns}.crt \
          -subj "/C=US/ST=State/L=City/O=Organization/CN=#{service_dns}"
      EOH
      creates "/etc/gitlab/ssl/#{service_dns}.key"
      action :run
    end
  end
end

# Set proper permissions on SSL files
file "/etc/gitlab/ssl/#{service_dns}.key" do
  owner 'root'
  group 'root'
  mode '0600'
  action :create
  only_if { node['metadata']['gitlab']['configure_ssl'] == 'true' }
end

file "/etc/gitlab/ssl/#{service_dns}.crt" do
  owner 'root'
  group 'root'
  mode '0644'
  action :create
  only_if { node['metadata']['gitlab']['configure_ssl'] == 'true' }
end

# Add initial root password to gitlab.rb if service not configured yet
execute 'set initial root password' do
  command <<-EOF
    echo "gitlab_rails['initial_root_password'] = '#{node['metadata']['gitlab']['admin_password']}'" >> /etc/gitlab/gitlab.rb
  EOF
  action :run
  not_if { ::File.exist?('/etc/cinc/service_configured') }
end

execute 'reconfigure gitlab' do
  command '/opt/gitlab/embedded/bin/runsvdir-start & gitlab-ctl reconfigure'
  action :run
  not_if { ::File.exist?('/etc/cinc/service_configured') }
end

# Remove initial root password from gitlab.rb after reconfiguration
execute 'remove initial root password' do
  command <<-EOF
    sed -i "/gitlab_rails\\['initial_root_password'\\]/d" /etc/gitlab/gitlab.rb
  EOF
  action :run
  only_if { ::File.exist?('/etc/cinc/service_configured') }
end

# Remove any lines containing initial_root_password from gitlab.rb
execute 'cleanup initial_root_password lines' do
  command <<-EOF
    sed -i "/initial_root_password/d" /etc/gitlab/gitlab.rb
  EOF
  action :run
end

file '/etc/cinc/service_configured' do
  action :create_if_missing
end

systemd_unit 'gitlab-runsvdir.service' do
  action [:enable, :start]
end

execute "reload nginx to apply SSL configuration" do
  command "gitlab-ctl restart nginx"
  action :nothing
  only_if { configure_ssl }
end
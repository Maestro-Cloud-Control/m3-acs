configure_ssl = node['metadata']['bareos_server']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['bareos_server']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['bareos_server']['vault_service_name']
domain = node['metadata']['bareos_server']['domain']
api_user_password = 'strongpassword' # node['metadata']['bareos_server']['api_user_password']

execute 'Bareos PSQL preparing' do
  user 'postgres'
  command "#{node['bareos']['scripts_dir']}/create_bareos_database && " \
          "#{node['bareos']['scripts_dir']}/make_bareos_tables && " \
          "#{node['bareos']['scripts_dir']}/update_bareos_tables && " \
          "#{node['bareos']['scripts_dir']}/grant_bareos_privileges"
  not_if "psql -c '\\l' | grep bareos"
end

template '/etc/bareos/bconsole.conf' do
  source 'bconsole.conf.erb'
  owner 'bareos'
  group 'bareos'
  mode '0600'
  sensitive true
  action :create
  variables(
    bconsole_password: node['metadata']['bareos_server']['bconsole_admin_password'],
    api_user: node['bareos']['bconsole_restapi_user'],
    api_password: node['metadata']['bareos_server']['bconsole_restapi_password']
  )
end

## Configure nginx and webui

execute 'Allow httpd network connections' do
  command 'setsebool -P httpd_can_network_connect on'
  only_if { node['platform_family'] == 'rhel' || node['platform_family'] == 'fedora' }
end

template '/etc/nginx/nginx.conf' do
  source 'nginx.conf.erb'
  owner 'root'
  group 'root'
  mode '0644'
  action :create
  only_if { node['platform_family'] == 'rhel' || node['platform_family'] == 'fedora' }
end

site_dirs = [
  '/etc/nginx/sites-available',
  '/etc/nginx/sites-enabled'
]

site_dirs.each do |dir|
  directory dir do
    owner 'root'
    group 'root'
    mode '0755'
    action :create
    recursive true
  end
end

template '/etc/bareos/bareos-dir.d/console/admin.conf' do
  source 'admin.conf.erb'
  owner 'bareos'
  group 'bareos'
  mode '0600'
  sensitive true
  action :create
  variables(
    password: node['metadata']['bareos_server']['webui_password']
  )
end

# template '/etc/bareos/bareos-dir.d/console/client-cleator-user.conf' do
#   source 'client-creator-user.conf.erb'
#   owner 'bareos'
#   group 'bareos'
#   mode '0600'
#   sensitive true
#   action :create
#   variables(
#     password: api_user_password
#   )
# end

# require 'base64'
# node.normal['bareos']['api_pass'] = Base64.strict_encode64(api_user_password)
# node.save

execute 'Remove default nginx site' do
  command 'rm -f /etc/nginx/sites-enabled/default /etc/nginx/sites-available/default'
end

# Determine PHP-FPM socket path based on platform
php_fpm_socket = case node['platform_family']
                 when 'rhel', 'fedora'
                   '/var/run/php-fpm/www.sock'
                 when 'debian'
                   '/var/run/php/php-fpm.sock'
                 else
                   '/var/run/php-fpm/www.sock'
                 end

# Remove previous elastic_stack_cluster entries from /etc/hosts
execute 'Remove domain entries from hosts' do
  command "sed -i '/\\.#{domain}$/d' /etc/hosts"
  action :run
end

# Update /etc/hosts with cluster nodes
execute 'Add Elastic cluster hosts entries' do
  command <<-EOF
    echo '#{node['ipaddress']}\tbareos.#{domain}' >> /etc/hosts
    echo '#{node['ipaddress']}\tbareos.internal.#{domain}' >> /etc/hosts
  EOF
end

if node['metadata']['bareos_server']['add_data_volume'] == 'true'
  mount_path node['bareos_server']['storage_dir'] do
    device node['bareos_server']['data_volume_device']
    fstype 'ext4'
    mount_options 'defaults'
    owner 'bareos'
    group 'bareos'
    action :mount
  end
end

if node['platform_family'] == 'rhel'
  execute 'Open Bareos ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=80/tcp
    firewall-cmd --permanent --add-port=443/tcp
    firewall-cmd --permanent --add-port=9101/tcp
    firewall-cmd --permanent --add-port=9102/tcp
    firewall-cmd --permanent --add-port=9103/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end

if configure_ssl && use_pki_cert
  # Retrieve Vault PKI service details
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

  # Retrieve Bareos Let's Encrypt certificate from Vault KV
  vault_certificates "bareos.#{domain}" do
    certificate_type 'letsencrypt'
    pki_server_uri lazy { node.run_state['vault_pki_url'] }
    access_token lazy { node.run_state['vault_pki_token'] }
    kv_secret_path "*.#{domain}"
    output_dir "#{node['bareos']['certs_dir']}"
    cert_filename 'public.crt'
    key_filename 'private.key'
    ca_filename 'ca.crt'
    owner 'bareos'
    group 'bareos'
    mode '0644'
    action :create
  end

  # Create marker file to indicate certificates are configured
  file '/etc/bareos/certs_configured' do
    content "Certificates configured at #{Time.now}"
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end
end

if configure_ssl && !use_pki_cert
  certs node['bareos']['certs_dir'] do
    ca_common_name 'Bareos Root CA'
    server_common_name 'Bareos Server Certificate'
    client_common_name 'Bareos Client Certificate'
    key_size 2048
    ca_validity_days 3650
    cert_validity_days 365
    owner 'bareos'
    group 'bareos'
    domain domain
    san_dns ["bareos.#{domain}", "bareos.internal.#{domain}", node['fqdn']]
    action [:create, :organize]
    only_if { configure_ssl }
    not_if { ::File.exist?("#{node['bareos']['certs_dir']}/public.crt") }
  end
end

template '/etc/bareos/bareos-dir.d/profile/webui-admin.conf' do
  source 'webui-admin.conf.erb'
  owner 'bareos'
  group 'bareos'
  mode '0640'
  sensitive true
  action :create_if_missing
end

# template '/etc/bareos/bareos-dir.d/profile/client-creator.conf' do
#   source 'client-creator.conf.erb'
#   owner 'bareos'
#   group 'bareos'
#   mode '0640'
#   sensitive true
#   action :create_if_missing
# end

template '/etc/nginx/sites-available/bareos-webui.conf' do
  source 'bareos-webui.conf.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    ssl_enabled: configure_ssl,
    ssl_cert_path: node['bareos']['certs_dir'] + '/public.crt',
    ssl_cert_key: node['bareos']['certs_dir'] + '/private.key',
    server_name: '_',
    webui_root: node['bareos']['webui_root'],
    php_fpm_socket: php_fpm_socket
  )
  action :create
end

link '/etc/nginx/sites-enabled/bareos-webui.conf' do
  to '/etc/nginx/sites-available/bareos-webui.conf'
  action :create
end

execute 'change console password' do
  command "sed -i '/Password /s/ =.*$/ = #{node['metadata']['bareos_server']['bconsole_admin_password']}/' /etc/bareos/bareos-dir.d/director/bareos-dir.conf"
  sensitive true
  action :run
end

services = [
  'bareos-sd',
  'bareos-fd',
  'bareos-dir',
  'nginx'
]

services.each do |srv|
  service srv do
    action [:enable, :start]
  end
end



node.normal['bareos']['server_configured'] = 'true'
node.normal['bareos']['server_name'] = node['name']
node.save
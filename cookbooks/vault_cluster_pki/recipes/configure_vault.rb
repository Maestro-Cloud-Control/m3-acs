require 'base64'

configure_ssl = node['metadata']['vault_cluster_pki']['configure_ssl'] == 'true'
domain = node['metadata']['vault_cluster_pki']['domain']
unique_id = node['metadata']['vault_cluster_pki']['unique_id']
vault_dns = "vault#{node['metadata']['vault_cluster_pki']['node_id']}.#{domain}"
configure_pki = node['metadata']['vault_cluster_pki']['configure_pki'] == 'true'
use_provided_cert = node['metadata']['vault_cluster_pki']['use_provided_cert'] == 'true'

# Remove previous vault_cluster_pki entries from /etc/hosts
execute 'remove vault_cluster_pki entries from hosts' do
  command "sed -i '/vault[0-9]*\\.#{domain}$/d' /etc/hosts"
  action :run
end

# Search for all vault_cluster_pki nodes with the same unique_id and collect their IPs and DNS
ruby_block 'add vault_cluster_pki nodes to hosts' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    tries = 0
    found_leader = false
    search_result = []
    until found_leader || tries >= 30
      result = query.search(:node, "roles:vault_cluster_pki AND metadata_vault_cluster_pki_unique_id:#{unique_id}")
      search_result = result.first
      found_leader = search_result.any? { |n| n['metadata']['vault_cluster_pki']['node_id'] == '1' }
      unless found_leader
        Chef::Log.info("Waiting for leader node (node_id=1) to appear in search results...")
        sleep 10
        tries += 1
      end
    end
    if !found_leader
      raise 'Leader node (node_id=1) not found in search results after 30 attempts.'
    end
    File.open('/etc/hosts', 'a') do |f|
      search_result.each do |n|
        vault_dns = "vault#{n['metadata']['vault_cluster_pki']['node_id']}.#{domain}"
        f.puts "#{n['ipaddress']} #{vault_dns}"
      end
    end
  end
  action :run
end

execute 'Add entry to hosts file' do
  command "echo '#{node['ipaddress']} #{vault_dns}' >> /etc/hosts"
  action :run
end

if configure_ssl && use_provided_cert
  directory "#{node['vault_cluster_pki']['certs_dir']}/CAs" do
    owner node['vault_cluster_pki']['user']
    group node['vault_cluster_pki']['group']
    mode '0755'
    recursive true
    action :create
  end

  file "#{node['vault_cluster_pki']['certs_dir']}/CAs/public.crt" do
    content Base64.decode64(node['metadata']['vault_cluster_pki']['provided_ca'])
    owner node['vault_cluster_pki']['user']
    group node['vault_cluster_pki']['group']
    mode '0640'
    not_if { ::File.exist?("#{node['vault_cluster_pki']['certs_dir']}/CAs/public.crt") }
  end

  file "#{node['vault_cluster_pki']['certs_dir']}/fullchain.crt" do
    content Base64.decode64(node['metadata']['vault_cluster_pki']['provided_fullchain'])
    owner node['vault_cluster_pki']['user']
    group node['vault_cluster_pki']['group']
    mode '0640'
    not_if { ::File.exist?("#{node['vault_cluster_pki']['certs_dir']}/fullchain.crt") }
  end

  file "#{node['vault_cluster_pki']['certs_dir']}/public.crt" do
    content Base64.decode64(node['metadata']['vault_cluster_pki']['provided_fullchain'])
    owner node['vault_cluster_pki']['user']
    group node['vault_cluster_pki']['group']
    mode '0640'
    not_if { ::File.exist?("#{node['vault_cluster_pki']['certs_dir']}/public.crt") }
  end

  file "#{node['vault_cluster_pki']['certs_dir']}/private.key" do
    content Base64.decode64(node['metadata']['vault_cluster_pki']['provided_privkey'])
    owner node['vault_cluster_pki']['user']
    group node['vault_cluster_pki']['group']
    mode '0600'
    not_if { ::File.exist?("#{node['vault_cluster_pki']['certs_dir']}/private.key") }
  end
end

if configure_ssl && !use_provided_cert
  if node['metadata']['vault_cluster_pki']['node_id'] == '1'
    vault_cluster_certs node['vault_cluster_pki']['certs_dir'] do
      ca_common_name 'Vault Root CA'
      server_common_name 'Vault Cluster Node certificate'
      client_common_name 'Vault Client Certificate'
      key_size 2048
      ca_validity_days 3650
      cert_validity_days 3650
      owner node['vault_cluster_pki']['user']
      group node['vault_cluster_pki']['group']
      domain domain
      san_dns ["*.#{domain}"]
      action [:create, :organize]
      not_if { ::File.exist?("#{node['vault_cluster_pki']['certs_dir']}/public.crt") }
    end
    
    execute 'Create fullchain certificate' do
      command "cat #{node['vault_cluster_pki']['certs_dir']}/public.crt #{node['vault_cluster_pki']['certs_dir']}/CAs/public.crt > #{node['vault_cluster_pki']['certs_dir']}/fullchain.crt"
      not_if { File.exist?("#{node['vault_cluster_pki']['certs_dir']}/fullchain.crt") }
      action :run
    end

    ruby_block 'Store certificates in node attributes' do
      block do
        node.normal['shared'] ||= {}
        node.normal['shared']['fullchain_crt'] = ::File.read("#{node['vault_cluster_pki']['certs_dir']}/fullchain.crt")
        node.normal['shared']['root_ca_crt'] = ::File.read("#{node['vault_cluster_pki']['certs_dir']}/CAs/public.crt")
        node.normal['shared']['server_crt'] = ::File.read("#{node['vault_cluster_pki']['certs_dir']}/public.crt")
        node.normal['shared']['server_key'] = ::File.read("#{node['vault_cluster_pki']['certs_dir']}/private.key")
        node.normal['shared']['client_crt'] = ::File.read("#{node['vault_cluster_pki']['certs_dir']}/client/public.crt")
        node.normal['shared']['client_key'] = ::File.read("#{node['vault_cluster_pki']['certs_dir']}/client/private.key")
        node.normal['shared']['cert_ready'] = 'true'
        node.save
      end
    end
  else
    ruby_block 'Wait for certificate generation on the first node...' do
      block do
        require 'chef/search/query'
        query = Chef::Search::Query.new
        tries = 0
        cert_ready = nil
        until cert_ready == 'true' || tries >= 30
          search_result = query.search(:node, "roles:vault_cluster_pki AND metadata_vault_cluster_pki_unique_id:#{unique_id} AND shared_cert_ready:true AND metadata_vault_cluster_pki_node_id:1")
          unless search_result.first.empty?
            cert_ready = search_result.first.first['shared']['cert_ready']
          end
          Chef::Log.info("Waiting for SSL certificate generation on the first node... #{cert_ready}")
          sleep 10
          tries += 1
        end

        if cert_ready != 'true'
          raise 'SSL certificate generation on the first node timed out.'
        end
        
        Chef::Log.info("SSL certificate generation completed. Retrieving certificates from the first node...")
        node.normal['shared'] ||= {}
        node.normal['shared']['fullchain_crt'] = search_result.first.first['shared']['fullchain_crt']
        node.normal['shared']['root_ca_crt'] = search_result.first.first['shared']['root_ca_crt']
        node.normal['shared']['server_crt'] = search_result.first.first['shared']['server_crt']
        node.normal['shared']['server_key'] = search_result.first.first['shared']['server_key']
        node.normal['shared']['client_crt'] = search_result.first.first['shared']['client_crt']
        node.normal['shared']['client_key'] = search_result.first.first['shared']['client_key']
        node.save
      end
      action :run
    end

    # Create SSL certificate directories and files
    dirs = [
      "#{node['vault_cluster_pki']['certs_dir']}",
      "#{node['vault_cluster_pki']['certs_dir']}/CAs",
      "#{node['vault_cluster_pki']['certs_dir']}/client"
    ]

    dirs.each do |dir|
      directory dir do
        owner node['vault_cluster_pki']['user']
        group node['vault_cluster_pki']['group']
        mode '0755'
        recursive true
        action :create
      end
    end

    file "#{node['vault_cluster_pki']['certs_dir']}/fullchain.crt" do
      content lazy { node['shared']['fullchain_crt'] }
      owner node['vault_cluster_pki']['user']
      group node['vault_cluster_pki']['group']
      mode '0644'
      action :create
    end

    file "#{node['vault_cluster_pki']['certs_dir']}/CAs/public.crt" do
      content lazy { node['shared']['root_ca_crt'] }
      owner node['vault_cluster_pki']['user']
      group node['vault_cluster_pki']['group']
      mode '0644'
      action :create
    end

    file "#{node['vault_cluster_pki']['certs_dir']}/public.crt" do
      content lazy { node['shared']['server_crt'] }
      owner node['vault_cluster_pki']['user']
      group node['vault_cluster_pki']['group']
      mode '0644'
      action :create
    end

    file "#{node['vault_cluster_pki']['certs_dir']}/private.key" do
      content lazy { node['shared']['server_key'] }
      owner node['vault_cluster_pki']['user']
      group node['vault_cluster_pki']['group']
      mode '0600'
      action :create
    end

    file "#{node['vault_cluster_pki']['certs_dir']}/client/public.crt" do
      content lazy { node['shared']['client_crt'] }
      owner node['vault_cluster_pki']['user']
      group node['vault_cluster_pki']['group']
      mode '0644'
      action :create
    end

    file "#{node['vault_cluster_pki']['certs_dir']}/client/private.key" do
      content lazy { node['shared']['client_key'] }
      owner node['vault_cluster_pki']['user']
      group node['vault_cluster_pki']['group']
      mode '0600'
      action :create
    end
  end
end

template "#{node['vault_cluster_pki']['config_dir']}/config.hcl" do
  source 'config.hcl.erb'
  owner node['vault_cluster_pki']['user']
  group node['vault_cluster_pki']['group']
  mode '0750'
  sensitive true
  variables(
    bind_address: "0.0.0.0",
    api_port: node['metadata']['vault_cluster_pki']['api_port'],
    cluster_port: node['metadata']['vault_cluster_pki']['cluster_port'],
    ssl_enabled: configure_ssl,
    tls_cert_file: "#{node['vault_cluster_pki']['certs_dir']}/fullchain.crt",
    tls_key_file: "#{node['vault_cluster_pki']['certs_dir']}/private.key",
    tls_min_version: "tls12",
    data_path: node['vault_cluster_pki']['data_dir'],
    node_id: node['metadata']['vault_cluster_pki']['node_id'],
    protocol: configure_ssl ? "https" : "http",
    node_dns: configure_ssl ? vault_dns : node['fqdn'],
    node_ip: node['ipaddress']
  )
  action :create
  not_if { File.exist?("#{node['vault_cluster_pki']['config_dir']}/config.hcl") }
end

template "/etc/systemd/system/vault.service" do
  source 'vault.service.erb'
  mode '0750'
  sensitive true
  variables(
    config_path: "#{node['vault_cluster_pki']['config_dir']}/config.hcl",
    log_path: "#{node['vault_cluster_pki']['log_dir']}/vault.log"
  )
  action :create
end

execute 'systemctl daemon-reload' do
  command 'systemctl daemon-reload'
  action :run
end

service 'vault' do
  action [:enable, :start]
end

# Configure firewall for RHEL-like systems
if platform_family?('rhel', 'fedora', 'amazon')
  api_port = node['metadata']['vault_cluster_pki']['api_port']
  cluster_port = node['metadata']['vault_cluster_pki']['cluster_port']
 
  execute "firewall-cmd add vault api port #{api_port}" do
    command "firewall-cmd --permanent --add-port=#{api_port}/tcp && firewall-cmd --reload"
    not_if "firewall-cmd --list-ports | grep -q '#{api_port}/tcp'"
  end
  
  # Add firewall rule for Vault cluster port
  execute "firewall-cmd add vault cluster port #{cluster_port}" do
    command "firewall-cmd --permanent --add-port=#{cluster_port}/tcp && firewall-cmd --reload"
    not_if "firewall-cmd --list-ports | grep -q '#{cluster_port}/tcp'"
  end
  
  Chef::Log.info("Firewall rules added for Vault API port #{api_port} and cluster port #{cluster_port}")
end


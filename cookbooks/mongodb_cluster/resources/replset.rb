provides :mongo_replset
unified_mode true

property :replset_name, String, name_property: true
property :port, Integer, default: lazy { node['mongodb']['port']} 
property :bind_ip, String, default: lazy {  node['mongodb']['bind']}
property :max_connection, Integer, default: lazy {  node['mongodb']['max_connection']}
property :node_count, Integer, default: lazy { node['mongodb']['node_count']} 

property :data_dir, String, required: true
property :config_dir, String, default: lazy { node['mongodb']['config_dir']}
property :ssl_dir, String, default: lazy { node['mongodb']['ssl_dir'] }
property :log_dir, String, default: lazy { node['mongodb']['log_dir'] }

property :admin_user, String, default: lazy { node['mongodb']['admin_username']}
property :admin_password, String, sensitive: true
property :owner, String, default: lazy { node['mongodb']['user']}
property :group, String, default: lazy { node['mongodb']['group']}
property :service_name, String, default: lazy { node['mongodb']['service_name']}

property :tls, [true, false], default: false
property :primary, [true, false], default: false
property :tls_cert, String, default: lazy {node['mongodb']['ssl_server_file']}
property :tls_ca, String, default: lazy { node['mongodb']['ssl_ca_file']}
property :tls_client_cert, String, default: lazy { node['mongodb']['ssl_client_file']}
property :domain, String, default: lazy { "#{name}.#{node['mongodb']['domain']}" }
property :key_file, String, default: lazy { node['mongodb']['key_file'] }


action :bootstrap do
  node_id = node['metadata']['mongodb_cluster']['node_id']
  unique_id = node['metadata']['mongodb_cluster']['unique_id']
  hostname = node['metadata']['mongodb_cluster']['hostname']
  domain = node['metadata']['mongodb_cluster']['domain']
  use_pki_cert = node['metadata']['mongodb_cluster']['use_pki_cert'] == 'true'
  vault_service_name = node['metadata']['mongodb_cluster']['vault_service_name']

  # Wait for all 3 MongoDB cluster nodes and collect their information
  ruby_block 'Wait for all MongoDB cluster nodes...' do
    block do
      cluster_info = wait_for_cluster_nodes(unique_id, domain, new_resource.node_count) #add var for number of node
      store_cluster_info(cluster_info)
      
      # Build hosts entries for all nodes
      ip_list = build_hosts_entries(cluster_info)
      node.run_state['new_hosts'] = ip_list
    end
  end

  if node['metadata']['mongodb_cluster']['add_data_volume']
    mount_path node['mongodb']['data_dir'] do
      device node['mongodb']['data_device_name']  #node['metadata']['mongodb_cluster']['device_name']
      fstype 'ext4'
      mount_options 'defaults'
      owner new_resource.owner
      group new_resource.group
      action :mount
    end
    execute 'fix_mongodb_data_permissions' do
      command "chown -R #{new_resource.owner}:#{new_resource.group} #{new_resource.data_dir}"
      action :run
    end
    mount_path "#{node['mongodb']['data_dir']}/journal" do
      device node['mongodb']['journal_device_name']
      fstype 'ext4'
      mount_options 'defaults'
      owner new_resource.owner
      group new_resource.group
      action :mount
    end
    execute 'fix_mongodb_journal_ownership' do
      command "chown -R #{new_resource.owner}:#{new_resource.group} #{new_resource.data_dir}"
      action :run
    end
  else
    directory new_resource.data_dir do
      owner new_resource.owner
      group new_resource.group
      mode '0700'
      recursive true
      action :create
    end
  end

  # Open firewall port for MongoDB on RHEL
  if node['platform_family'] == 'rhel'
    execute 'Open Logstash port in firewall' do
      command <<-EOF
      firewall-cmd --permanent --add-port=#{new_resource.port}/tcp
      firewall-cmd --reload
      EOF
      action :run
      only_if { `systemctl is-active firewalld`.chomp == 'active' }
    end

    execute 'Add SELinux port exception for MongoDB' do
      command "semanage port -a -t mongod_port_t -p tcp #{new_resource.port}"
      action :run
      only_if { `getenforce`.chomp != 'Disabled' }
    end
  end


  # Update /etc/hosts with MongoDB cluster nodes if domain is not provided
  file '/etc/hosts' do
    content lazy {
      hosts_content = ::File.read('/etc/hosts')
      ip_list = node.run_state['new_hosts'] 
      hosts_content = hosts_content.gsub(/^.*mongodb[123].*$/,'')
      hosts_content + "\n# MongoDB cluster nodes\n" + ip_list + "\n"
    }
    owner 'root'
    group 'root'
    mode '0644'
    action :create
    not_if { ::File.read('/etc/hosts').include?('MongoDB cluster nodes') } 
  end

  if new_resource.tls && new_resource.primary
    if use_pki_cert
      # Use Vault PKI for certificate management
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

      directory new_resource.ssl_dir + "/CAs" do
        owner new_resource.owner
        group new_resource.group
        mode '0755'
        recursive true
        action :create
      end

      directory new_resource.ssl_dir + "/server" do
        owner new_resource.owner
        group new_resource.group
        mode '0755'
        recursive true
        action :create
      end

      directory new_resource.ssl_dir + "/client" do
        owner new_resource.owner
        group new_resource.group
        mode '0755'
        recursive true
        action :create
      end

      # Retrieve mongodb mTLS certificate from Vault PKI
      vault_certificates "mongodb-server#{node_id}.#{domain}" do
        certificate_type 'subdomain'
        fqdn "mongodb.#{domain}"
        alt_names ["*.#{domain}"]
        pki_server_uri lazy { node.run_state['vault_pki_url'] }
        access_token lazy { node.run_state['vault_pki_token'] }
        output_dir new_resource.ssl_dir
        cert_filename 'server/server.crt'
        key_filename 'server/server.key'
        ca_filename 'CAs/public.crt'
        owner new_resource.owner
        group new_resource.group
        mode '0600'
        action :create
      end

      execute 'combine_mongo_pem' do
        command <<-EOH
          cat #{new_resource.ssl_dir}/server/server.key \
              > #{new_resource.ssl_dir}/mongodb.pem
          echo "" >> #{new_resource.ssl_dir}/mongodb.pem
          cat #{new_resource.ssl_dir}/server/server.crt \
              >> #{new_resource.ssl_dir}/mongodb.pem
          echo "" >> #{new_resource.ssl_dir}/mongodb.pem
          cat #{new_resource.ssl_dir}/CAs/public.crt \
              >> #{new_resource.ssl_dir}/mongodb.pem
        EOH
        creates "#{new_resource.ssl_dir}/mongodb.pem"
      end

      # Retrieve mongodb mTLS certificate from Vault PKI
      vault_certificates "mongodb-client#{node_id}.#{domain}" do
        certificate_type 'mtls'
        fqdn new_resource.domain
        alt_names [new_resource.domain,"#{hostname}.#{domain}"]
        pki_server_uri lazy { node.run_state['vault_pki_url'] }
        access_token lazy { node.run_state['vault_pki_token'] }
        output_dir new_resource.ssl_dir
        cert_filename 'client/client.crt'
        key_filename 'client/client.key'
        ca_filename 'CAs/public.crt'
        owner new_resource.owner
        group new_resource.group
        mode '0600'
        action :create
      end

      execute 'combine_mongo_pem' do
        command <<-EOH
          cat #{new_resource.ssl_dir}/client/client.key \
              > #{new_resource.ssl_dir}/client.pem
          echo "" >> #{new_resource.ssl_dir}/client.pem
          cat #{new_resource.ssl_dir}/client/client.crt \
              >> #{new_resource.ssl_dir}/client.pem
          echo "" >> #{new_resource.ssl_dir}/client.pem
          cat #{new_resource.ssl_dir}/CAs/public.crt \
              >> #{new_resource.ssl_dir}/client.pem
        EOH
        creates "#{new_resource.ssl_dir}/client.pem"
      end
      
      # Generate keyfile for internal cluster auth  
      execute 'generate_keyfile' do
        user 'mongod'
        command <<-EOF
          openssl rand -base64 756 > #{new_resource.ssl_dir}/mongo-key.pem
          chmod 600 #{new_resource.ssl_dir}/mongo-key.pem
        EOF
        creates "#{new_resource.ssl_dir}/mongo-key.pem"
      end
    else
      mongo_certs new_resource.config_dir do
        certs_dir new_resource.ssl_dir
        server_common_name "Mongo #{new_resource.replset_name}"
        client_common_name "Mongo Client #{new_resource.replset_name}"
        owner new_resource.owner
        group new_resource.group
        domain node['metadata']['mongodb_cluster']['domain']
        action  [:prepare, :create, :combine, :set_permission]
        not_if { ::File.exist?('/etc/cinc/.mongodb_initialized') }
      end 
    end
    # Store certificates in node attributes for sharing with replicas
    ruby_block 'Store certificates and keyfile in node attributes' do
      block do
        node.normal['shared'] ||= {}
        node.normal['shared']['root_ca_crt'] = ::File.read(new_resource.tls_ca)
        node.normal['shared']['server_pem'] = ::File.read(new_resource.tls_cert)
        node.normal['shared']['client_pem'] = ::File.read(new_resource.tls_client_cert)

        node.normal['shared']['mongodb_key'] = ::File.read(new_resource.key_file)

        node.normal['shared']['cert_ready'] = 'true'
        node.save  
      end
      not_if node['shared']['cert_ready']
    end
  end
end  

action :create do
  template "#{new_resource.config_dir}/mongod.conf" do 
    source 'mongod_replica.conf.erb'
    owner new_resource.owner
    group new_resource.group
    mode '0640'
    variables(
      bind_ip: new_resource.bind_ip,
      port: new_resource.port,
      data_dir: new_resource.data_dir,
      log_dir: new_resource.log_dir,
      authorization: ::File.exist?('/etc/cinc/.mongodb_initialized') ? 'enabled' : 'disabled',
      max_connections: new_resource.max_connection,
      replset_name: new_resource.replset_name,
      tls: new_resource.tls,
      tls_cert: new_resource.tls_cert,
      tls_ca: new_resource.tls_ca,
      key_file: new_resource.key_file,
    )
    sensitive true
    notifies :restart, "service[#{new_resource.service_name}]", :delayed
  end

  service "#{new_resource.service_name}" do
    supports status: true, restart: true, reload: true
    action [:enable, :start]
    ignore_failure false
  end

  template '/tmp/init_replset.js' do
    source 'init_replset.js.erb'
    owner new_resource.owner
    group new_resource.group
    mode '0644'
    variables(
      replset_name: new_resource.replset_name,
      members: ["#{new_resource.domain}:#{new_resource.port}"]
    )
    only_if { new_resource.primary }
  end

  execute 'wait_for_mongodb_initial' do
    command "#{mongo_base_cmd} --eval \"db.adminCommand('ping')\""
    retries 30
    retry_delay 2
    action :run
    not_if { ::File.exist?('/etc/cinc/.mongodb_initialized') }
    notifies :run, "ruby_block[mark_service_ready]", :immediately
  end

  ruby_block 'mark_service_ready' do
    block do
      node.normal['shared']['mongod_ready'] = 'true'
      node.save
    end
    action :nothing
  end

  ruby_block 'wait_for_all_mongo_services_on_nodes' do
    block do
      unless all_mongo_nodes_ready(new_resource.node_count)
        raise 'Not all MongoDB nodes are ready yet'
      end
    end
    retries 30          
    retry_delay 10
    action :run
    only_if { new_resource.primary }
    not_if { ::File.exist?('/etc/cinc/.mongodb_initialized') }
  end

  execute 'init_replset' do
    command "#{mongo_base_cmd} --file /tmp/init_replset.js"
    only_if { new_resource.primary }
    not_if { ::File.exist?('/etc/cinc/.mongodb_initialized') }
  end

  execute 'wait_for_mongodb_primary' do
    command "#{mongo_base_cmd} --eval \"rs.isMaster().ismaster\""
    retries 30
    retry_delay 10
    action :run
    not_if { ::File.exist?('/etc/cinc/.mongodb_initialized') }
    notifies :run, "execute[create_admin_#{new_resource.replset_name}]" 
  end

  execute "create_admin_#{new_resource.replset_name}" do
    command  "#{mongo_base_cmd} --eval \"db.getSiblingDB('admin').createUser({user:'#{new_resource.admin_user}', pwd: '#{new_resource.admin_password}', roles: [ { role: 'userAdminAnyDatabase', db: 'admin' }, { role: 'clusterAdmin', db: 'admin' } ]})\""
    not_if { ::File.exist?('/etc/cinc/.mongodb_initialized') }
    only_if { new_resource.primary }
    notifies :create, "template[#{new_resource.config_dir}/mongod.conf]", :immediately
  end

  # Wait for MongoDB to be ready after enabling auth
  execute 'wait_for_mongodb' do
    command "#{mongo_base_cmd} --username #{new_resource.admin_user} --password #{new_resource.admin_password} --authenticationDatabase admin --eval \"db.adminCommand('ping')\""
    retries 30
    retry_delay 10
    action :run
    only_if { new_resource.primary }
    notifies :create, "template[#{new_resource.config_dir}/mongod.conf]", :immediately
    not_if { ::File.exist?('/etc/cinc/.mongodb_initialized') }
  end

  # Mark service as initialized
  file '/etc/cinc/.mongodb_initialized' do
    content "MongoDB initialized at #{Time.now}\n"
    owner 'root'
    group 'root'
    mode '0644'
  end

  template '/tmp/add_members.js' do
    source 'add_members.js.erb'
    owner new_resource.owner
    group new_resource.group
    mode '0644'
    variables(
      members: ["#{new_resource.domain}:#{new_resource.port}"]
    )
    only_if { new_resource.primary == false }
    not_if { ::File.exist?('/etc/cinc/.mongodb_replicaset_member_initialized') }
  end

  execute 'add_secondary' do
    command "#{mongo_replicaset_base_cmd} --username #{new_resource.admin_user} --password #{new_resource.admin_password} --authenticationDatabase admin --file /tmp/add_members.js"
    action :run
    only_if { new_resource.primary == false }
    not_if { ::File.exist?('/etc/cinc/.mongodb_replicaset_member_initialized') }
  end

  # Mark service as initialized
  file '/etc/cinc/.mongodb_replicaset_member_initialized' do
    content "MongoDB replicaset member initialized at #{Time.now}\n"
    owner 'root'
    group 'root'
    mode '0644'
  end
end

# helpers
action_class do
  def mongo_base_cmd
    cmd = "mongosh --host #{new_resource.domain} --port #{new_resource.port}"
    cmd += " --tls --tlsCertificateKeyFile #{new_resource.tls_client_cert} --tlsCAFile #{new_resource.tls_ca}" if new_resource.tls
    cmd
  end

  def mongo_replicaset_base_cmd
    cmd = "mongosh #{node['mongodb_cluster']['mongo_uri']}"
    cmd += " --tls --tlsCertificateKeyFile #{new_resource.tls_client_cert} --tlsCAFile #{new_resource.tls_ca}" if new_resource.tls
    cmd
  end
end

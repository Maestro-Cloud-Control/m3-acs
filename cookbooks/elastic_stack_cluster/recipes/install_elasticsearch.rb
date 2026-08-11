unique_id = node['metadata']['elastic_stack_cluster']['unique_id']
node_id = node['metadata']['elastic_stack_cluster']['node_id']
hostname = node['metadata']['elastic_stack_cluster']['hostname']
domain = node['metadata']['elastic_stack_cluster']['domain']
configure_ssl = node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['elastic_stack_cluster']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['elastic_stack_cluster']['vault_service_name']
node_number = node['metadata']['elastic_stack_cluster']['node_number']
certs_dir = node['elastic_stack_cluster']['certs_dir']
node.normal['shared'] = {}
node.normal['shared']['certs_ready'] = 'false'
node.save

user node['elastic_stack_cluster']['user'] do
  shell '/bin/false'
  system true
  action :create
end

# Create elasticsearch user and group
group node['elastic_stack_cluster']['group'] do
  members ['root', node['elastic_stack_cluster']['user']]
  action :create
end

if node['metadata']['elastic_stack_cluster']['add_data_volume'] == 'true'
  mount_path node['elastic_stack_cluster']['data_dir'] do
    device node['elastic_stack_cluster']['add_data_volume_device']
    fstype 'ext4'
    owner 'elasticsearch'
    group 'elasticsearch'
    mount_options 'defaults'
    action :mount
  end
else
  directory node['elastic_stack_cluster']['data_dir'] do
    mode '0700'
    owner 'elasticsearch'
    group 'elasticsearch'
    action :create
    recursive true
  end
end

# Install Elasticsearch
package ['elasticsearch'] do
  version node['elastic_stack_cluster']['components_version']
  action :install
end

# Install Unzip
package ['unzip'] do
  action :install
end

# Set ownership recursively for data directory after package installation
execute 'set_elasticsearch_data_ownership' do
  command "chown -R elasticsearch:elasticsearch #{node['elastic_stack_cluster']['data_dir']}"
  action :run
end

# SSL configuration if enabled
directory node['elastic_stack_cluster']['certs_dir'] do 
  owner 'elasticsearch'
  group 'elasticsearch'
  mode '0700'
  action :create
  recursive true
end

if configure_ssl && !use_pki_cert
  ssl_certs 'elastic_stack_cluster_ca' do
    ca_name 'ElasticStack Cluster Root CA'
    output_dir node['elastic_stack_cluster']['certs_dir']
    cluster true
    node_id node_id
    unique_id unique_id
    role_name 'elastic_stack_cluster'
    key_size 4096
    validity_days 3650
    organization 'ElasticStack Cluster'
    ca_cert_filename 'elastic-stack-ca.crt'
    ca_key_filename 'elastic-stack-ca.key'
    owner 'elasticsearch'
    group 'elasticsearch'
    action :create_ca
  end

  # All nodes generate their own certificates
  ssl_certs 'elastic_stack_cluster_cert' do
    output_dir node['elastic_stack_cluster']['certs_dir']
    common_name "#{hostname}.#{domain}"
    san_dns ["#{hostname}.#{domain}"]
    ca_cert_filename 'elastic-stack-ca.crt'
    ca_key_filename 'elastic-stack-ca.key'
    cert_filename 'elastic-stack.crt'
    key_filename 'elastic-stack.key'
    cert_validity_days 3650
    owner 'elasticsearch'
    group 'elasticsearch'
    action :generate_cert
  end

  # Create fullchain certificate combining server cert and CA cert for Java SSL validation
  file "#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack.fullchain.crt" do
    content lazy {
      cert = ::File.read("#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack.crt")
      ca = ::File.read("#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack-ca.crt")
      "#{cert}\n#{ca}"
    }
    owner 'elasticsearch'
    group 'elasticsearch'
    mode '0644'
    action :create
  end
end

if configure_ssl && use_pki_cert
  vault_service_name = node['metadata']['elastic_stack_cluster']['vault_service_name']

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

  vault_certificates "#{hostname}.#{domain}" do
    certificate_type 'subdomain'
    pki_server_uri lazy { node.run_state['vault_pki_url'] }
    access_token lazy { node.run_state['vault_pki_token'] }
    fqdn "#{hostname}.#{domain}"
    alt_names ["#{hostname}.#{domain}"]
    output_dir "#{node['elastic_stack_cluster']['certs_dir']}"
    cert_filename 'elastic-stack.crt'
    key_filename 'elastic-stack.key'
    ca_filename 'elastic-stack-ca.crt'
    owner node['elastic_stack_cluster']['user']
    group node['elastic_stack_cluster']['group']
    mode '0600'
    action :create
  end

  # Store shared certificates in node attributes for non-first nodes
  ruby_block 'Store shared certs in node attributes' do
    block do
      node.normal['shared'] = {} unless node.normal['shared']
      node.normal['shared']['ca'] = ::File.read("#{certs_dir}/elastic-stack-ca.crt")
      node.normal['shared']['certs_ready'] = 'true'
      node.save
      Chef::Log.info("Stored and saved shared certificates in node attributes for node #{node['metadata']['elastic_stack_cluster']['node_number']}")
    end
    action :run
  end

  # Create fullchain certificate combining server cert and CA cert for Java SSL validation
  file "#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack.fullchain.crt" do
    content lazy {
      cert = ::File.read("#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack.crt")
      ca = ::File.read("#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack-ca.crt")
      "#{cert}\n#{ca}"
    }
    owner 'elasticsearch'
    group 'elasticsearch'
    mode '0644'
    action :create
  end
end

# Populate Elasticsearch cluster discovery settings from cluster_data
ruby_block 'populate_elasticsearch_cluster_data' do
  block do
    cluster_nodes = node.run_state['elastic_stack_cluster_nodes']
    # Filter only Elasticsearch nodes (those with numeric node_id)
    es_nodes = cluster_nodes.select { |n| n['hostname'] =~ /\d+$/ }
    
    # discovery.seed_hosts: list of both IPs and FQDNs for cluster discovery
    discovery_seed_hosts = es_nodes.flat_map { |n| [n['ipaddress'], n['fqdn']] }
    node.run_state['discovery_seed_hosts'] = discovery_seed_hosts
    
    # cluster.initial_master_nodes: list of all ES node FQDNs for cluster bootstrap
    initial_master_nodes = es_nodes.map { |n| n['fqdn'] }
    node.run_state['initial_master_nodes'] = initial_master_nodes

    protocol = configure_ssl ? 'https' : 'http'
    connection_hosts = es_nodes.map { |n| "#{protocol}://#{n['fqdn']}:9200" }

    hosts_entry = es_nodes.map { |n| "#{n['ipaddress']} #{n['fqdn']}" }.join("\n")
    
    # Export to node attributes for persistence
    node.normal['elastic_stack_cluster']['discovery_seed_hosts'] = discovery_seed_hosts
    node.normal['elastic_stack_cluster']['initial_master_nodes'] = initial_master_nodes
    if node['metadata']['elastic_stack_cluster']['configure_as_monitoring_service'] == 'true'
      node.normal['monitoring']['connection_hosts'] = connection_hosts
      node.normal['monitoring']['hosts_entry'] = hosts_entry
      node.normal['monitoring']['beats_password'] = node['metadata']['elastic_stack_cluster']['beats_writer_password']
      node.normal['monitoring']['ca_content'] = ::File.read("#{certs_dir}/elastic-stack-ca.crt") if configure_ssl
      node.normal['monitoring']['server_configured'] = "true"
    end
    node.save
    
    Chef::Log.info("Elasticsearch discovery seed hosts: #{discovery_seed_hosts.join(', ')}")
    Chef::Log.info("Elasticsearch initial master nodes: #{initial_master_nodes.join(', ')}")
  end
  action :run
end


# file '/etc/cinc/.es_configured' do
#   content "Elasticsearch configuration created at #{Time.now}"
#   owner 'root'
#   group 'root'
#   mode '0644'
#   action :nothing
# end

template '/etc/elasticsearch/elasticsearch.yml' do
  source 'elasticsearch.yml.erb'
  owner 'elasticsearch'
  group 'elasticsearch'
  mode '0644'
  variables(
    cluster_name: node['elastic_stack_cluster']['cluster_name'],
    node_name: "#{hostname}.#{domain}",
    path_data: node['elastic_stack_cluster']['data_dir'],
    path_repo: node['elastic_stack_cluster']['snapshots_repo_dir'],
    network_host: node['ipaddress'],
    http_port: node['elastic_stack_cluster']['port'],
    discovery_seed_hosts: lazy { node['elastic_stack_cluster']['discovery_seed_hosts'] },
    initial_master_nodes: lazy { node['elastic_stack_cluster']['initial_master_nodes'] },
    security_enabled: node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true',
    pem_provided: true,
    security_transport_ssl_enabled: node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true',
    security_transport_ssl_verification_mode: 'certificate',
    security_transport_ssl_certificate: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack.fullchain.crt",
    security_transport_ssl_key: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack.key",
    security_transport_ssl_certificate_authorities: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack-ca.crt",
    security_transport_ssl_keystore_path: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-transport-cert.p12",
    security_transport_ssl_truststore_path: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-transport-cert.p12",
    security_http_ssl_enabled: node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true',
    security_http_ssl_certificate: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack.fullchain.crt",
    security_http_ssl_key: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack.key",
    security_http_ssl_keystore_path: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-http-cert.p12",
    security_http_ssl_truststore_path: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-http-cert.p12",
    s3_protocol: lazy {
      if node['metadata']['elastic_stack_cluster']['enable_backup'] == 'true'
        snapshot_storage_uri = node['metadata']['elastic_stack_cluster']['snapshot_storage_uri']
        snapshot_storage_uri.start_with?('https://') ? 'https' : 'http'
      else
        nil
      end
    }
  )
  action :create
  # not_if { ::File.exist?('/etc/cinc/.es_configured') }
  # notifies :create, 'file[/etc/cinc/.es_configured]', :immediately
end

if node['platform_family'] == 'rhel'
  execute 'Add firewall exception for port 9200' do
    command 'firewall-cmd --permanent --add-port=9200/tcp && firewall-cmd --reload'
    not_if 'firewall-cmd --list-ports | grep "9200/tcp"'
  end

  execute 'Add firewall exception for port 9300' do
    command 'firewall-cmd --permanent --add-port=9300/tcp && firewall-cmd --reload'
    not_if 'firewall-cmd --list-ports | grep "9300/tcp"'
  end
end

service 'elasticsearch' do
  action [:enable, :start]
end

# Wait for Elasticsearch to be ready (only on node 1)
ruby_block 'wait_for_elasticsearch_cluster' do
  block do
    # Create HTTP client using library helper
    client = ElasticsearchHTTP.create_client(node)
    http_ssl_enabled = node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true'
    protocol = http_ssl_enabled ? 'https' : 'http'

    Chef::Log.info("Waiting for Elasticsearch cluster to be ready (#{protocol})...")
    
    30.times do |attempt|
      begin
        Chef::Log.info("Elasticsearch readiness check - attempt #{attempt + 1}/30")
        
        # Check basic connectivity first using simple GET to root
        response = client[:http].get('/')
        
        Chef::Log.info("Received response code: #{response.code}")
        
        # Accept both 200 (no security) and 401 (security enabled, needs auth) as "ready" states
        if response.code.to_i == 200
          Chef::Log.info("Elasticsearch cluster node is up and responding (#{protocol}) after #{attempt + 1} attempts.")
          break
        elsif response.code.to_i == 401
          Chef::Log.info("Elasticsearch cluster node is up and responding with security (#{protocol}) after #{attempt + 1} attempts.")
          # 401 means security is working and cluster is ready for password setup
          break
        else
          Chef::Log.info("Elasticsearch cluster check received #{response.code}, retrying in 15 seconds...")
        end
      rescue => e
        Chef::Log.info("Elasticsearch cluster not ready yet: #{e.message} - retrying in 15 seconds...")
      end
      sleep 15
    end
  end
  only_if { node['metadata']['elastic_stack_cluster']['node_id'] == '1' }
end

# Set Elastic superuser password (Run Only Once on Node 1)
ruby_block 'set elastic password' do
  block do
    require 'json'
    
    # Get the desired elastic password from metadata
    elastic_password = node['metadata']['elastic_stack_cluster']['elastic_super_password']
    url = ElasticsearchHTTP.build_url(node)
    bin_dir = node['elastic_stack_cluster']['bin_dir']
    configure_ssl = node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true'
    use_pki_cert = node['metadata']['elastic_stack_cluster']['use_pki_cert'] == 'true'
    certs_dir = node['elastic_stack_cluster']['certs_dir']
    
    Chef::Log.info("Setting password for elastic user using elasticsearch-reset-password")
    
    # Step 1: Auto-generate a password using elasticsearch-reset-password
    Chef::Log.info("Step 1: Auto-generating bootstrap password...")
    
    # Build command with proper SSL certificate handling for self-signed certs
    auto_command = "#{bin_dir}/elasticsearch-reset-password -u elastic -b --auto --url #{url}"
    
    # For self-signed certificates (non-PKI), add fullchain cert to the command
    if configure_ssl && !use_pki_cert
      # Use bash -c to properly handle environment variable
      auto_command = "ELASTICSEARCH_SSL_CERTIFICATEAUTHORITIES=#{certs_dir}/elastic-stack.fullchain.crt #{auto_command} 2>&1"
    else
      auto_command = "#{auto_command} 2>&1"
    end
    
    Chef::Log.info("Executing: #{auto_command.sub(/ELASTICSEARCH_SSL_CERTIFICATEAUTHORITIES=.*?#{Regexp.escape(certs_dir)}/, 'ELASTICSEARCH_SSL_CERTIFICATEAUTHORITIES=***')}")
    
    auto_output = `#{auto_command}`
    auto_exit_status = $?.exitstatus
    
    if auto_exit_status != 0
      Chef::Log.error("Failed to auto-generate password. Exit status: #{auto_exit_status}")
      Chef::Log.error("Command output: #{auto_output}")
      raise "Failed to auto-generate elastic password. Exit status: #{auto_exit_status}. Output: #{auto_output}"
    end
    
    # Extract the auto-generated password from output
    # Output format: "New value: <password>"
    auto_password = auto_output.match(/New value: (.+)$/)[1].strip rescue nil
    
    if auto_password.nil? || auto_password.empty?
      raise "Failed to extract auto-generated password from output: #{auto_output}"
    end
    
    Chef::Log.info("Auto-generated password successfully. Now changing to desired password...")
    
    # Step 2: Change password to the desired one using API
    client = ElasticsearchHTTP.create_client(node)
    
    response = ElasticsearchHTTP.request(
      client,
      :post,
      '/_security/user/elastic/_password',
      'elastic',
      auto_password,
      body: { password: elastic_password }
    )
    
    if response.code.to_i == 200
      Chef::Log.info("Elastic superuser password successfully changed to desired password.")
    else
      raise "Failed to change elastic password: #{response.code} - #{response.body}"
    end

    # Create a marker file to indicate elastic password has been set
    ::File.write('/etc/elasticsearch/elastic_password_set', "elastic password set at #{Time.now}")
  end
  action :run
  only_if { node['metadata']['elastic_stack_cluster']['node_id'] == '1' }
  not_if { ::File.exist?('/etc/elasticsearch/elastic_password_set') }
end

ruby_block 'verify elastic password and connectivity' do
  block do
    elastic_password = node['metadata']['elastic_stack_cluster']['elastic_super_password']
    
    # Create HTTP client using library helper
    client = ElasticsearchHTTP.create_client(node)
    
    # Verify elastic password by authenticating with retry logic
    max_attempts = 3
    success = false
    last_error = nil
    
    max_attempts.times do |attempt|
      begin
        response = ElasticsearchHTTP.request(
          client,
          :get,
          '/_security/_authenticate',
          'elastic',
          elastic_password
        )

        if response.code.to_i == 200
          Chef::Log.info("Elastic superuser password is valid and connectivity confirmed.")
          success = true
          break
        else
          last_error = "Attempt #{attempt + 1}: #{response.code} - #{response.body}"
          Chef::Log.warn(last_error)
        end
      rescue => e
        last_error = "Attempt #{attempt + 1}: #{e.message}"
        Chef::Log.warn(last_error)
      end
      
      sleep 2 if attempt < max_attempts - 1
    end
    
    unless success
      # Remove marker file so password can be reset on next run
      ::File.delete('/etc/elasticsearch/elastic_password_set') if ::File.exist?('/etc/elasticsearch/elastic_password_set')
      Chef::Log.error("Removed marker file due to authentication failure")
      raise "Failed to authenticate elastic user after #{max_attempts} attempts. Last error: #{last_error}"
    end
  end
  action :run
  only_if { node['metadata']['elastic_stack_cluster']['node_id'] == '1' }
  only_if { ::File.exist?('/etc/elasticsearch/elastic_password_set') }
end

# Create kibana_admin user early (needed by Kibana nodes before other users)
ruby_block 'create_kibana_admin_user' do
  block do
    require 'json'

    elastic_password = node['metadata']['elastic_stack_cluster']['elastic_super_password']
    kibana_admin_password = node['metadata']['elastic_stack_cluster']['kibana_admin_password']
    
    # Create HTTP client using library helper
    client = ElasticsearchHTTP.create_client(node)

    # Create kibana_admin user with necessary roles for Kibana
    user_body = {
      password: kibana_admin_password,
      roles: ['kibana_system', 'kibana_admin', 'superuser']
    }

    user_response = ElasticsearchHTTP.request(
      client,
      :get,
      '/_security/user/kibana_admin',
      'elastic',
      elastic_password
    )

    if user_response.code.to_i == 404
      Chef::Log.info("User kibana_admin does not exist. Creating it now.")
      create_response = ElasticsearchHTTP.request(
        client,
        :put,
        '/_security/user/kibana_admin',
        'elastic',
        elastic_password,
        body: user_body
      )
      unless [200, 201].include?(create_response.code.to_i)
        raise "Failed to create user kibana_admin: #{create_response.code} - #{create_response.body}"
      end
      Chef::Log.info("User kibana_admin created successfully with roles: #{user_body[:roles].join(', ')}.")
    elsif user_response.code.to_i == 200
      current_user = JSON.parse(user_response.body)['kibana_admin'] rescue nil
      if current_user.nil? || current_user['roles'].sort != user_body[:roles].sort
        Chef::Log.info("User kibana_admin exists but roles differ. Updating it.")
        update_response = ElasticsearchHTTP.request(
          client,
          :put,
          '/_security/user/kibana_admin',
          'elastic',
          elastic_password,
          body: user_body
        )
        unless [200, 201].include?(update_response.code.to_i)
          raise "Failed to update user kibana_admin: #{update_response.code} - #{update_response.body}"
        end
        Chef::Log.info("User kibana_admin updated successfully with roles: #{user_body[:roles].join(', ')}.")
      else
        Chef::Log.info("User kibana_admin already exists and matches. Skipping update.")
      end
    else
      raise "Failed to check user kibana_admin: #{user_response.code} - #{user_response.body}"
    end
    
    # Store kibana_admin password in node attributes for retrieval by Kibana nodes
    node.normal['elastic_stack_cluster']['kibana_admin_password'] = kibana_admin_password
    node.save
    
    # Create a marker file
    ::File.write('/etc/elasticsearch/kibana_admin_created', "kibana_admin user created at #{Time.now}")
  end
  action :run
  only_if { node['metadata']['elastic_stack_cluster']['node_id'] == '1' }
  only_if { ::File.exist?('/etc/elasticsearch/elastic_password_set') }
  not_if { ::File.exist?('/etc/elasticsearch/kibana_admin_created') }
end

# Create additional roles and users (after kibana_admin is ready)
ruby_block 'create_additional_roles_and_users' do
  block do
    require 'json'

    elastic_password = node['metadata']['elastic_stack_cluster']['elastic_super_password']
    
    # Create HTTP client using library helper
    client = ElasticsearchHTTP.create_client(node)

    # --- Roles definitions ---
    roles = {
      # COMMENTED OUT - Logstash temporarily disabled
      # 'logstash_writer' => {
      #   cluster: ['monitor', 'manage_ilm', 'manage_index_templates', 'manage_pipeline'],
      #   indices: [
      #     { names: ['logstash-*', 'logs-*', 'metrics-*', 'apm-*', 'traces-apm*', '*'], privileges: ['create', 'write', 'create_index', 'auto_configure', 'manage'] }
      #   ]
      # },
      'external_writer' => {
        cluster: [],
        indices: [
          { names: ['*'], privileges: ['create', 'write', 'create_index'] }
        ]
      },
      'beats_setup' => {
        cluster: ['monitor', 'manage_ilm', 'manage_index_templates'],
        indices: [
          { names: ['metricbeat-*', 'filebeat-*', 'heartbeat-*', 'auditbeat-*', '.monitoring-beats-*'], privileges: ['manage', 'write', 'create_index', 'auto_configure'] }
        ]
      },
      'beats_writer' => {
        cluster: ['monitor', 'read_ilm'],
        indices: [
          { names: ['metricbeat-*', 'filebeat-*', 'heartbeat-*', 'auditbeat-*'], privileges: ['create_doc', 'auto_configure', 'read'] }
        ]
      },
      'data_reader' => {
        cluster: ['monitor'],
        indices: [
          { names: ['*'], privileges: ['read', 'view_index_metadata'] }
        ]
      },
      'kibana_admin_role' => {
        cluster: ['monitor', 'manage_index_templates', 'manage_ilm', 'manage_ml', 'manage_security', 'manage', 'manage_own_api_key'],
        indices: [
          { names: ['.kibana*', '.kibana_*', '.reporting*', '.apm-*', '.monitoring-*'], privileges: ['all'] },
          { names: ['*'], privileges: ['read', 'write', 'view_index_metadata', 'create_index', 'index', 'manage'] }
        ],
        applications: [
          {
            application: 'kibana-.kibana',
            privileges: ['all'],
            resources: ['*']
          }
        ]
      },
      'kibana_all_view' => {
        cluster: ['monitor'],
        indices: [
          { names: ['.kibana*'], privileges: ['read'] },
          { names: ['*'], privileges: ['read', 'view_index_metadata'] }
        ],
        applications: [
          {
            application: 'kibana-.kibana',
            privileges: [
              'feature_dashboard.read',
              'feature_discover.read',
              'feature_visualize.read',
              'feature_canvas.read',
              'feature_maps.read',
              'feature_ml.read',
              'feature_dev_tools.read',
              'feature_advancedSettings.read',
              'feature_indexPatterns.read',
              'feature_savedObjectsManagement.read'
            ],
            resources: [ 'space:*' ]
          }
        ]
      }
    }

    roles.each do |role_name, role_body|
      role_response = ElasticsearchHTTP.request(
        client,
        :get,
        "/_security/role/#{role_name}",
        'elastic',
        elastic_password
      )

      if role_response.code.to_i == 404
        Chef::Log.info("Role #{role_name} does not exist. Creating it now.")
        create_response = ElasticsearchHTTP.request(
          client,
          :put,
          "/_security/role/#{role_name}",
          'elastic',
          elastic_password,
          body: role_body
        )
        unless [200, 201].include?(create_response.code.to_i)
          raise "Failed to create role #{role_name}: #{create_response.code} - #{create_response.body}"
        end
        Chef::Log.info("Role #{role_name} created successfully.")
      elsif role_response.code.to_i == 200
        current_role = JSON.parse(role_response.body)[role_name] rescue nil
        if current_role.nil? || current_role['indices'] != role_body[:indices] || current_role['cluster'] != role_body[:cluster]
          Chef::Log.info("Role #{role_name} exists but differs. Updating it.")
          update_response = ElasticsearchHTTP.request(
            client,
            :put,
            "/_security/role/#{role_name}",
            'elastic',
            elastic_password,
            body: role_body
          )
          unless [200, 201].include?(update_response.code.to_i)
            raise "Failed to update role #{role_name}: #{update_response.code} - #{update_response.body}"
          end
          Chef::Log.info("Role #{role_name} updated successfully.")
        else
          Chef::Log.info("Role #{role_name} already exists and matches. Skipping update.")
        end
      else
        raise "Failed to check role #{role_name}: #{role_response.code} - #{role_response.body}"
      end
    end

    # --- Users definitions (kibana_admin is created separately earlier) ---
    users = {
      'kibana_viewer' => {
        password: node['metadata']['elastic_stack_cluster']['kibana_viewer_password'],
        roles: ['kibana_all_view', 'data_reader']
      },
      'external_writer' => {
        password: node['metadata']['elastic_stack_cluster']['external_writer_password'],
        roles: ['external_writer', 'data_reader']
      }
    }
    
    # beats_setup user is always created - Kibana needs it for filebeat/metricbeat/heartbeat/auditbeat setup
    users['beats_setup'] = {
      password: node['metadata']['elastic_stack_cluster']['beats_setup_password'],
      roles: ['beats_setup', 'kibana_admin', 'ingest_admin']
    }

    # Add beats_writer only if configured as monitoring service
    if node['metadata']['elastic_stack_cluster']['configure_as_monitoring_service'] == 'true'
      users['beats_writer'] = {
        password: node['metadata']['elastic_stack_cluster']['beats_writer_password'],
        roles: ['beats_writer']
      }
    end
    
    # COMMENTED OUT - Logstash temporarily disabled
    # Add logstash_internal only if Logstash is enabled
    # if node['metadata']['elastic_stack_cluster']['enable_logstash'] == 'true'
    #   users['logstash_internal'] = {
    #     password: node['metadata']['elastic_stack_cluster']['logstash_internal_password'],
    #     roles: ['logstash_writer']
    #   }
    # end

    users.each do |username, user_body|
      user_response = ElasticsearchHTTP.request(
        client,
        :get,
        "/_security/user/#{username}",
        'elastic',
        elastic_password
      )

      if user_response.code.to_i == 404
        Chef::Log.info("User #{username} does not exist. Creating it now.")
        create_response = ElasticsearchHTTP.request(
          client,
          :put,
          "/_security/user/#{username}",
          'elastic',
          elastic_password,
          body: user_body
        )
        unless [200, 201].include?(create_response.code.to_i)
          raise "Failed to create user #{username}: #{create_response.code} - #{create_response.body}"
        end
        Chef::Log.info("User #{username} created successfully with roles: #{user_body[:roles].join(', ')}.")
      elsif user_response.code.to_i == 200
        current_user = JSON.parse(user_response.body)[username] rescue nil
        if current_user.nil? || current_user['roles'].sort != user_body[:roles].sort
          Chef::Log.info("User #{username} exists but roles differ. Updating it.")
          update_response = ElasticsearchHTTP.request(
            client,
            :put,
            "/_security/user/#{username}",
            'elastic',
            elastic_password,
            body: user_body
          )
          unless [200, 201].include?(update_response.code.to_i)
            raise "Failed to update user #{username}: #{update_response.code} - #{update_response.body}"
          end
          Chef::Log.info("User #{username} updated successfully with roles: #{user_body[:roles].join(', ')}.")
        else
          Chef::Log.info("User #{username} already exists and matches. Skipping update.")
        end
      else
        raise "Failed to check user #{username}: #{user_response.code} - #{user_response.body}"
      end
    end
    
    # COMMENTED OUT - Logstash temporarily disabled
    # Store Logstash password in node attributes for retrieval by other nodes
    # if node['metadata']['elastic_stack_cluster']['logstash_internal_password']
    #   node.normal['elastic_stack_cluster']['logstash_password'] = node['metadata']['elastic_stack_cluster']['logstash_internal_password']
    #   node.save
    # end
    
    # Store Beats passwords for monitoring purposes
    if node['metadata']['elastic_stack_cluster']['beats_writer_password']
      node.normal['elastic_stack_cluster']['beats_password'] = node['metadata']['elastic_stack_cluster']['beats_writer_password']
      
      # Also store in monitoring structure for external services
      node.normal['monitoring'] = {} unless node.normal['monitoring']
      node.normal['monitoring']['shared'] = {} unless node.normal['monitoring']['shared']
      node.normal['monitoring']['shared']['beats_writer_password'] = node['metadata']['elastic_stack_cluster']['beats_writer_password']
      node.save
    end
    
    # Store beats_setup password (either from metadata or generated)
    if node['elastic_stack_cluster']['beats_setup_password_generated']
      node.normal['elastic_stack_cluster']['beats_setup_password'] = node['elastic_stack_cluster']['beats_setup_password_generated']
      
      # Also store in monitoring structure for Kibana node
      node.normal['monitoring'] = {} unless node.normal['monitoring']
      node.normal['monitoring']['shared'] = {} unless node.normal['monitoring']['shared']
      node.normal['monitoring']['shared']['beats_setup_password'] = node['elastic_stack_cluster']['beats_setup_password_generated']
      node.save
    end

    node.normal['monitoring']['shared']['ca'] = ::File.read("#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack-ca.crt")
    node.save 

    # Create a marker file to indicate additional users have been created
    ::File.write('/etc/elasticsearch/.additional_users_created', 'Additional users and roles created successfully')
  end
  action :run
  only_if { node['metadata']['elastic_stack_cluster']['node_id'] == '1' }
  only_if { ::File.exist?('/etc/elasticsearch/kibana_admin_created') }
  not_if { ::File.exist?('/etc/elasticsearch/.additional_users_created') }
end

if node['metadata']['elastic_stack_cluster']['enable_backup'] == 'true' && node['elastic_stack_cluster']['snapshot_storage_configured'] != 'true'
  protocol = node['metadata']['elastic_stack_cluster']['snapshot_storage_uri'].start_with?('https://') ? 'https' : 'http'
  bash 'Add S3 credentials to Elasticsearch keystore' do
    user node['elastic_stack_cluster']['user']
    code <<-EOH
      set -e
      # Add S3 credentials to keystore
      echo '#{node['metadata']['elastic_stack_cluster']['snapshot_storage_access_key']}' | \
        /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f s3.client.minio.access_key
      
      echo '#{node['metadata']['elastic_stack_cluster']['snapshot_storage_secret_key']}' | \
        /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f s3.client.minip.secret_key

      touch /etc/elasticsearch/.s3_credentials_added
    EOH
    sensitive true
    live_stream true
    only_if { node['metadata']['elastic_stack_cluster']['node_id'] == '1' }
    not_if { ::File.exist?('/etc/elasticsearch/.s3_credentials_added') }
    notifies :restart, 'service[elasticsearch]', :immediately
  end
  
  # Step 2: Wait for Elasticsearch to be ready after keystore update and restart
  ruby_block 'Wait for Elasticsearch restarts' do
    block do
      require 'net/http'
      
      # Create HTTP client using library helper
      client = ElasticsearchHTTP.create_client(node)
      elastic_password = node['metadata']['elastic_stack_cluster']['elastic_super_password']
      
      max_attempts = 60
      max_attempts.times do |attempt|
        begin
          # Try to authenticate to verify ES is fully ready
          response = ElasticsearchHTTP.request(
            client,
            :get,
            '/_cluster/health',
            'elastic',
            elastic_password
          )
          
          if response.code.to_i == 200
            Chef::Log.info("Elasticsearch is ready with S3 configuration after restart (attempt #{attempt + 1})")
            break
          else
            Chef::Log.debug("Elasticsearch health check returned #{response.code}, retrying...")
          end
        rescue => e
          Chef::Log.debug("Waiting for Elasticsearch after S3 setup: #{e.message}")
        end
        sleep 10
      end
    end
    only_if { node['metadata']['elastic_stack_cluster']['node_id'] == '1' }
    only_if { ::File.exist?('/etc/elasticsearch/.additional_users_created') }
    only_if { ::File.exist?('/etc/elasticsearch/.s3_credentials_added') }
  end

  # Step 4: Configure Snapshot repository using S3-compatible API
  ruby_block 'Configure S3 Snapshot repository' do
    block do
      require 'json'

      elastic_password = node['metadata']['elastic_stack_cluster']['elastic_super_password']
      
      # Create HTTP client using library helper
      client = ElasticsearchHTTP.create_client(node)

      # Parse MinIO endpoint
      snapshot_storage_uri = node['metadata']['elastic_stack_cluster']['snapshot_storage_uri']
      snapshot_storage_bucket = node['metadata']['elastic_stack_cluster']['snapshot_storage_bucket']
      
      # Determine protocol from URI
      protocol = snapshot_storage_uri.start_with?('https://') ? 'https' : 'http'
      
      Chef::Log.info("Configuring S3 snapshot repository with endpoint: #{snapshot_storage_uri}, bucket: #{snapshot_storage_bucket}, protocol: #{protocol}")

      # Configure snapshot repository for S3-compatible storage (MinIO)
      # Reference: https://www.elastic.co/docs/deploy-manage/tools/snapshot-and-restore/s3-repository
      # Remove protocol prefix from URI
      endpoint_without_protocol = snapshot_storage_uri.gsub(/^https?:\/\//, '')
      
      repo_settings = {
        bucket: snapshot_storage_bucket,
        client: 'minio',
        endpoint: endpoint_without_protocol,
        path_style_access: true
      }
      
      response = ElasticsearchHTTP.request(
        client,
        :put,
        '/_snapshot/minio-snapshot-repository',
        'elastic',
        elastic_password,
        body: {
          type: 's3',
          settings: repo_settings
        }
      )

      # Handle the response
      if response.code.to_i == 200
        Chef::Log.info("S3 snapshot repository configured successfully.")
        Chef::Log.info("Repository settings: bucket=#{snapshot_storage_bucket}, endpoint=#{snapshot_storage_uri}, protocol=#{protocol}")
      else
        error_body = JSON.parse(response.body) rescue response.body
        Chef::Log.error("Failed to configure snapshot repository: #{response.code}")
        Chef::Log.error("Response: #{error_body}")
        raise "Failed to configure S3 snapshot repository: #{response.code} - #{response.body}"
      end
    end
    sensitive false
    only_if { node['metadata']['elastic_stack_cluster']['node_id'] == '1' }
    only_if { ::File.exist?('/etc/elasticsearch/.additional_users_created') }
    only_if { ::File.exist?('/etc/elasticsearch/.s3_credentials_added') }
    not_if { ::File.exist?('/etc/elasticsearch/snapshot_repo_configured') }
    action :run
  end
  
  # Step 5: Configure daily snapshot policy with SLM (Snapshot Lifecycle Management)
  ruby_block 'Configure daily snapshot policy' do
    block do
      require 'json'

      elastic_password = node['metadata']['elastic_stack_cluster']['elastic_super_password']
      
      # Create HTTP client using library helper
      client = ElasticsearchHTTP.create_client(node)

      # SLM policy configuration
      # Schedule: Daily at 1:30 AM (0 30 1 * * ?)
      # Retention: Keep snapshots for 30 days, minimum 1, maximum 30
      # Reference: https://www.elastic.co/guide/en/elasticsearch/reference/current/slm-api-put-policy.html
      slm_policy = {
        schedule: '0 30 1 * * ?',
        name: '<daily-snap-{now/d}>',
        repository: 'minio-snapshot-repository',
        config: {
          indices: ['*'],
          include_global_state: true,
          ignore_unavailable: false,
          partial: false
        },
        retention: {
          expire_after: '30d',
          min_count: 1,
          max_count: 30
        }
      }

      Chef::Log.info("Configuring snapshot lifecycle policy: daily-snapshots")
      Chef::Log.info("Schedule: Daily at 01:30 AM UTC, Retention: 30 days")

      # Configure snapshot lifecycle policy
      response = ElasticsearchHTTP.request(
        client,
        :put,
        '/_slm/policy/daily-snapshots',
        'elastic',
        elastic_password,
        body: slm_policy
      )

      # Handle the response
      if response.code.to_i == 200
        Chef::Log.info("Daily snapshot policy configured successfully.")
        
        # Optionally verify the policy was created
        verify_response = ElasticsearchHTTP.request(
          client,
          :get,
          '/_slm/policy/daily-snapshots',
          'elastic',
          elastic_password
        )
        
        if verify_response.code.to_i == 200
          policy_info = JSON.parse(verify_response.body)
          Chef::Log.info("Verified snapshot policy: #{policy_info.keys.first}")
        end
      else
        error_body = JSON.parse(response.body) rescue response.body
        Chef::Log.error("Failed to configure snapshot policy: #{response.code}")
        Chef::Log.error("Response: #{error_body}")
        raise "Failed to configure daily snapshot policy: #{response.code} - #{response.body}"
      end
    end
    sensitive true
    only_if { node['metadata']['elastic_stack_cluster']['node_id'] == '1' }
    only_if { ::File.exist?('/etc/elasticsearch/.additional_users_created') }
    only_if { ::File.exist?('/etc/elasticsearch/snapshot_repo_configured') }
    not_if { ::File.exist?('/etc/elasticsearch/snapshot_policy_configured') }
    action :run
  end

  # Create marker files after successful configuration
  file '/etc/elasticsearch/snapshot_repo_configured' do
    content "Configured at #{Time.now}"
    owner 'elasticsearch'
    group 'elasticsearch'
    mode '0644'
    action :create
    only_if { node['metadata']['elastic_stack_cluster']['node_id'] == '1' }
  end

  file '/etc/elasticsearch/snapshot_policy_configured' do
    content "Configured at #{Time.now}"
    owner 'elasticsearch'
    group 'elasticsearch'
    mode '0644'
    action :create
    only_if { node['metadata']['elastic_stack_cluster']['node_id'] == '1' }
  end

  node.normal['elastic_stack_cluster']['snapshot_storage_configured'] = 'true'
  node.save
end

ruby_block 'build service_secret' do
  block do
    require 'base64'
    require 'json'

    cluster_nodes = node.run_state['elastic_stack_cluster_nodes']
    es_nodes = cluster_nodes.select { |n| n['hostname'] =~ /\d+$/ }
    es_nodes_fqdns = es_nodes.map { |n| n['fqdn'] }

    secrets = {
      'node1'        => es_nodes_fqdns.sort[0],
      'node2'        => es_nodes_fqdns.sort[1],
      'node3'        => es_nodes_fqdns.sort[2],
      'password'     => node['metadata']['elastic_stack_cluster']['external_writer_password'],
      'port'         => "9200",
      'username'     => "external_writer"
    }

    if configure_ssl
      ca_pem   = ::File.read("#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack-ca.crt")
      secrets['ca']  = Base64.strict_encode64(ca_pem)
    end
    node.run_state['service_secret'] = secrets
  end
  only_if { node_id == '1' }
end

file '/etc/cinc/service_secret.json' do
  owner     'root'
  group     'root'
  mode      '0600'
  sensitive true
  content   lazy { JSON.pretty_generate(node.run_state['service_secret']) }
  action    :create
  only_if { node_id == '1' }
end
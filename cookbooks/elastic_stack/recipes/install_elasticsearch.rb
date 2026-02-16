#
# Cookbook Name:: elastic_stack
# Recipe:: install_elasticsearch
#

# Create elasticsearch user and group
group 'elasticsearch' do
  gid 122
  action :create
end

user 'elasticsearch' do
  uid 115
  gid 122
  home '/nonexistent'
  shell '/bin/false'
  system true
  action :create
end


if node['metadata']['elastic_stack']['add_data_volume'] == 'true'
  mount_path node['elastic_stack']['elasticsearch']['data_dir'] do
    device node['elastic_stack']['add_data_volume_device']
    fstype 'ext4'
    owner 'elasticsearch'
    group 'elasticsearch'
    mount_options 'defaults'
    action :mount
  end
else
  directory node['elastic_stack']['elasticsearch']['data_dir'] do
    mode '0700'
    owner 'elasticsearch'
    group 'elasticsearch'
    action :create
    recursive true
  end
end

# Install Elasticsearch

case node['platform_family']
when 'debian'
  directory '/etc/apt/keyrings' do
    mode '0755'
    owner 'root'
    group 'root'
  end

  remote_file '/etc/apt/keyrings/elastic-7.x.gpg.asc' do
    source 'https://artifacts.elastic.co/GPG-KEY-elasticsearch'
    mode '0644'
    owner 'root'
    group 'root'
  end

  execute 'dearmor elastic gpg key' do
    command 'gpg --dearmor -o /etc/apt/keyrings/elastic-7.x.gpg /etc/apt/keyrings/elastic-7.x.gpg.asc'
    not_if { ::File.exist?('/etc/apt/keyrings/elastic-7.x.gpg') }
  end

  file '/etc/apt/sources.list.d/elastic-7.x.list' do
    content "deb [signed-by=/etc/apt/keyrings/elastic-7.x.gpg] https://artifacts.elastic.co/packages/7.x/apt stable main\n"
    owner 'root'
    group 'root'
    mode '0644'
  end

  apt_update 'after_elastic_repo' do
    action :update
  end

when 'rhel'
  yum_repository 'elasticsearch' do
    description 'Elasticsearch repository for 7.x packages'
    baseurl 'https://artifacts.elastic.co/packages/7.x/yum'
    gpgcheck true
    gpgkey 'https://artifacts.elastic.co/GPG-KEY-elasticsearch'
    enabled true
    action :create
  end

  execute 'yum_update' do
    command 'yum -y update'
    action :run
  end

  package 'java-11-openjdk' do
    action :install
  end

  # Enable the repository temporarily for installation
  # execute 'enable elasticsearch repo for installation' do
  #   command 'yum-config-manager --enable elasticsearch'
  #   action :run
  # end
  
end

package 'elasticsearch' do
  version node['elastic_stack']['components_version']
  action :install
end

replace_or_add 'set discovery.type to single-node' do
  path '/etc/elasticsearch/elasticsearch.yml'
  pattern '^#?\s*discovery\.type:.*'
  line 'discovery.type: single-node'
end

replace_or_add 'set network.host to 0.0.0.0' do
  path '/etc/elasticsearch/elasticsearch.yml'
  pattern '^#?\s*network\.host:.*'
  line 'network.host: 0.0.0.0'
  notifies :restart, 'service[elasticsearch]', :immediately
end

# Generate TLS certificates
certs_dir = node['elastic_stack']['elasticsearch']['certs_dir']
ca_common_name = 'Elasticsearch Root CA'
server_common_name = node['fqdn'] || 'localhost'
ca_validity_days = 3650
cert_validity_days = 825
key_size = 2048

directory certs_dir do
  owner 'root'
  group 'root'
  mode '0755'
  recursive true
end

# Root CA
execute 'generate_root_ca_key' do
  command <<-EOH
    openssl req -new -x509 -nodes \
      -keyout #{certs_dir}/rootCA.key \
      -out #{certs_dir}/rootCA.crt \
      -days #{ca_validity_days} \
      -subj "/CN=#{ca_common_name}"
  EOH
  creates "#{certs_dir}/rootCA.key"
  notifies :run, 'execute[set_root_ca_key_permissions]', :immediately
end

execute 'set_root_ca_key_permissions' do
  command "chmod 600 #{certs_dir}/rootCA*"
  action :nothing
end

# Server key
execute 'generate_server_key' do
  command "openssl genrsa -out #{certs_dir}/http.key #{key_size}"
  creates "#{certs_dir}/http.key"
  notifies :run, 'execute[set_server_key_permissions]', :immediately
end

execute 'set_server_key_permissions' do
  command "chmod 600 #{certs_dir}/http.key && chown elasticsearch:elasticsearch #{certs_dir}/http.key"
  action :nothing
end

# Server CSR
execute 'generate_server_csr' do
  command <<-EOH
    openssl req -new \
      -key #{certs_dir}/http.key \
      -subj "/CN=#{server_common_name}" \
      -out #{certs_dir}/http.csr
  EOH
  creates "#{certs_dir}/http.csr"
end

# Server certificate signed by our Root CA
san_list = "DNS:elastic_stack,DNS:localhost,DNS:#{server_common_name},IP:127.0.0.1,IP:0.0.0.0,IP:#{node['ipaddress']}"
san_config = "#{certs_dir}/san.cnf"

file san_config do
  content "[req_ext]\nsubjectAltName=#{san_list}\n"
  owner 'root'
  group 'root'
  mode '0644'
end

execute 'generate_server_cert' do
  command <<-EOH
    openssl x509 -req -days #{cert_validity_days} \
      -in #{certs_dir}/http.csr \
      -CA #{certs_dir}/rootCA.crt \
      -CAkey #{certs_dir}/rootCA.key \
      -CAcreateserial \
      -out #{certs_dir}/http.crt \
      -extfile #{san_config} \
      -extensions req_ext
  EOH
  creates "#{certs_dir}/http.crt"
  notifies :restart, 'service[elasticsearch]', :immediately
end

# Ensure elasticsearch can read the certs
execute 'set_server_cert_permissions' do
  command "chown elasticsearch:elasticsearch #{certs_dir}/http.crt #{certs_dir}/rootCA.crt && chmod 644 #{certs_dir}/http.crt #{certs_dir}/rootCA.crt"
  only_if { ::File.exist?("#{certs_dir}/http.crt") && ::File.exist?("#{certs_dir}/rootCA.crt") }
end

# Append TLS settings to elasticsearch.yml
ruby_block 'append_tls_http_settings' do
  block do
    file_path = '/etc/elasticsearch/elasticsearch.yml'
    config_lines = <<~CONFIG

      # Enable TLS/SSL on HTTP (REST) interface
      xpack.security.enabled: true
      xpack.security.http.ssl.enabled: true
      xpack.security.http.ssl.key: certs/http.key
      xpack.security.http.ssl.certificate: certs/http.crt
      xpack.security.http.ssl.certificate_authorities: certs/rootCA.crt
      xpack.security.http.ssl.verification_mode: certificate
    CONFIG

    file = Chef::Util::FileEdit.new(file_path)
    config_lines.each_line do |line|
      file.insert_line_if_no_match(/#{Regexp.escape(line.strip)}/, line)
    end
    file.write_file
  end
  not_if { File.readlines('/etc/elasticsearch/elasticsearch.yml').grep(/xpack\.security\.http\.ssl\.enabled:\s*true/).any? }
  notifies :restart, 'service[elasticsearch]', :immediately
end

service 'elasticsearch' do
  action [:enable, :start]
end

ruby_block 'wait_for_elasticsearch' do
  block do
    require 'net/http'
    require 'uri'
    require 'openssl'

    certs_dir = node['elastic_stack']['elasticsearch']['certs_dir']
    uri = URI.parse("https://127.0.0.1:9200")

    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    http.verify_mode = OpenSSL::SSL::VERIFY_PEER
    http.ca_file = "#{certs_dir}/rootCA.crt"  # Root CA we created earlier

    30.times do |attempt|
      begin
        response = http.get('/')
        if response.code.to_i == 200
          Chef::Log.info("Elasticsearch is up and responding over HTTPS after #{attempt + 1} attempts.")
          break
        else
          Chef::Log.debug("Elasticsearch HTTPS check received #{response.code}, retrying...")
        end
      rescue => e
        Chef::Log.debug("Elasticsearch not ready yet (#{e.message})")
      end
      sleep 2
    end
  end
end

# Generate Elastic Passwords (Run Only Once)
ruby_block 'generate elastic passwords' do
  block do
    # Run the command to generate passwords
    command = '/usr/share/elasticsearch/bin/elasticsearch-setup-passwords auto --batch'
    output = `#{command}`
    raise 'Failed to run elasticsearch-setup-passwords' unless $?.success?

    # Parse the output to extract the elastic password
    elastic_password = output.match(/PASSWORD elastic = (\S+)/)[1]
    raise 'Failed to extract elastic password from output' if elastic_password.nil?

    # Store the elastic password in the Chef run state
    node.run_state['bootstrap_password'] = elastic_password
    Chef::Log.info("Elastic password successfully generated and stored in run_state.")

    # Create a marker file to indicate passwords have been generated
    ::File.write('/etc/elasticsearch/passwords_initialized', "elastic:#{elastic_password}")
  end
  action :run
  sensitive true
  not_if { ::File.exist?('/etc/elasticsearch/passwords_initialized') }
end

ruby_block 'set elastic password' do
  block do
    require 'net/http'
    require 'uri'
    require 'json'
    require 'openssl'

    # Retrieve the bootstrap password from the marker file
    bootstrap_password = if node.run_state['bootstrap_password']
                           node.run_state['bootstrap_password']
                         else
                           ::File.read('/etc/elasticsearch/passwords_initialized').match(/elastic:(\S+)/)[1]
                         end

    # Define the HTTPS endpoint and credentials
    uri = URI.parse("https://127.0.0.1:9200/_security/user/elastic/_password")
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    http.verify_mode = OpenSSL::SSL::VERIFY_PEER
    http.ca_file = "#{certs_dir}/rootCA.crt" # Path to the Root CA certificate

    # Prepare the request
    request = Net::HTTP::Post.new(uri.path, { 'Content-Type' => 'application/json' })
    request.basic_auth('elastic', bootstrap_password)
    request.body = { password: node['metadata']['elastic_stack']['elastic_super_password'] }.to_json

    # Make the request
    response = http.request(request)
    unless response.code.to_i == 200
      raise "Failed to set elastic password: #{response.code} - #{response.body}"
    end

    # Create a marker file to indicate the password has been set
    ::File.write('/etc/elasticsearch/elastic_password_set', "Password set for elastic user")
    Chef::Log.info("Elastic password successfully set and marker file created.")
  end
  action :run
  sensitive true
  only_if { ::File.exist?('/etc/elasticsearch/passwords_initialized') }
  not_if { ::File.exist?('/etc/elasticsearch/elastic_password_set') }
end

ruby_block 'verify elastic password' do
  block do
    require 'net/http'
    require 'uri'
    require 'json'
    require 'openssl'

    # Define the HTTPS endpoint and credentials
    uri = URI.parse("https://127.0.0.1:9200/_security/_authenticate")
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    http.verify_mode = OpenSSL::SSL::VERIFY_PEER
    http.ca_file = "#{certs_dir}/rootCA.crt" # Use the variable for the certificate path

    # Prepare the request
    request = Net::HTTP::Get.new(uri.path)
    request.basic_auth('elastic', node['metadata']['elastic_stack']['elastic_super_password'])

    # Execute the request
    response = http.request(request)

    # Handle the response
    if response.code.to_i == 200
      Chef::Log.info("Elastic password is valid.")
    else
      raise "Failed to authenticate elastic user: #{response.code} - #{response.body}"
    end
  end
  action :run
  sensitive true
end

ruby_block 'generate_kibana_system_password' do
  block do
    require 'securerandom'
    password_file = '/etc/elasticsearch/kibana_system_password'

    if ::File.exist?(password_file)
      # Reuse existing password
      saved_password = ::File.read(password_file).strip
      node.run_state['kibana_system_password'] = saved_password
      Chef::Log.info("Loaded existing kibana_system password from secure file.")
    else
      # Generate new password
      password = SecureRandom.urlsafe_base64(20)
      node.run_state['kibana_system_password'] = password

      # Store in a secure file for future converge runs
      ::File.write(password_file, password)
      File.chmod(0600, password_file)
      Chef::Log.info("Generated new kibana_system password and stored securely.")
    end
  end
  action :run
  not_if { ::File.exist?('/etc/elasticsearch/kibana_system_password_set') }
end

ruby_block 'set kibana_system password' do
  block do
    require 'net/http'
    require 'uri'
    require 'json'
    require 'openssl'
    require 'base64'

    password = node.run_state['kibana_system_password']
    raise 'kibana_system_password is not set!' if password.nil? || password.empty?

    uri = URI.parse("https://127.0.0.1:9200/_security/user/kibana_system/_password")
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    http.verify_mode = OpenSSL::SSL::VERIFY_PEER
    http.ca_file = "#{certs_dir}/rootCA.crt"

    request = Net::HTTP::Post.new(uri.path, { 'Content-Type' => 'application/json' })
    request.basic_auth('elastic', node['metadata']['elastic_stack']['elastic_super_password'])
    request.body = { password: password }.to_json

    response = http.request(request)

    unless response.code.to_i == 200
      raise "Failed to set kibana_system password: #{response.code} - #{response.body}"
    end

    Chef::Log.info("kibana_system password successfully set in Elasticsearch.")
  end
  not_if { ::File.exist?('/etc/elasticsearch/kibana_system_password_set') }
  notifies :create, 'file[/etc/elasticsearch/kibana_system_password_set]', :immediately
end

file '/etc/elasticsearch/kibana_system_password_set' do
  content 'true'
  owner 'root'
  group 'root'
  mode '0600'
  action :nothing
end

ruby_block 'create_roles_and_users' do
  block do
    require 'net/http'
    require 'uri'
    require 'json'
    require 'openssl'
    require 'base64'

    elastic_password = node['metadata']['elastic_stack']['elastic_super_password']
    certs_dir = node['elastic_stack']['elasticsearch']['certs_dir']
    uri_base = "https://127.0.0.1:9200/_security"

    http = Net::HTTP.new('127.0.0.1', 9200)
    http.use_ssl = true
    http.verify_mode = OpenSSL::SSL::VERIFY_PEER
    http.ca_file = "#{certs_dir}/rootCA.crt"

    def send_request(http, uri, method, body = nil, headers = {})
      request = case method
                when :get then Net::HTTP::Get.new(uri, headers)
                when :post then Net::HTTP::Post.new(uri, headers)
                when :put then Net::HTTP::Put.new(uri, headers)
                end
      request.body = body.to_json if body
      http.request(request)
    end

    headers = {
      'Content-Type' => 'application/json',
      'Authorization' => "Basic #{Base64.strict_encode64("elastic:#{elastic_password}")}"
    }

    # --- Roles definitions ---
    roles = {
      'logstash_writer' => {
        cluster: [],
        indices: [
          { names: ['*'], privileges: ['create', 'write', 'create_index'] }
        ]
      },
      'external_writer' => {
        cluster: [],
        indices: [
          { names: ['*'], privileges: ['create', 'write', 'create_index'] }
        ]
      },
      'data_reader' => {
        cluster: [],
        indices: [
          { names: ['*'], privileges: ['read', 'view_index_metadata'] }
        ]
      },
      'kibana_all_view' => {
        cluster: [],
        indices: [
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
      uri_role = URI("#{uri_base}/role/#{role_name}")
      role_response = send_request(http, uri_role, :get, nil, headers)

      if role_response.code.to_i == 404
        Chef::Log.info("Role #{role_name} does not exist. Creating it now.")
        create_response = send_request(http, uri_role, :put, role_body, headers)
        unless [200, 201].include?(create_response.code.to_i)
          raise "Failed to create role #{role_name}: #{create_response.code} - #{create_response.body}"
        end
        Chef::Log.info("Role #{role_name} created successfully.")
      elsif role_response.code.to_i == 200
        current_role = JSON.parse(role_response.body)[role_name] rescue nil
        if current_role.nil? || current_role['indices'] != role_body[:indices] || current_role['cluster'] != role_body[:cluster]
          Chef::Log.info("Role #{role_name} exists but differs. Updating it.")
          update_response = send_request(http, uri_role, :put, role_body, headers)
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

    # --- Users definitions ---
    users = {
      'kibana_admin' => {
        password: node['metadata']['elastic_stack']['kibana_admin_password'],
        roles: ['kibana_admin', 'data_reader']
      },
      'kibana_viewer' => {
        password: node['metadata']['elastic_stack']['kibana_viewer_password'],
        roles: ['kibana_read_only', 'data_reader', 'kibana_all_view']
      },
      'logstash' => {
        password: node['metadata']['elastic_stack']['logstash_password'],
        roles: ['logstash_writer', 'logstash_system']
      },
      'external_writer' => {
        password: node['metadata']['elastic_stack']['external_writer_password'],
        roles: ['external_writer', 'data_reader']
      }
    }

    users.each do |username, user_body|
      uri_user = URI("#{uri_base}/user/#{username}")
      user_response = send_request(http, uri_user, :get, nil, headers)

      if user_response.code.to_i == 404
        Chef::Log.info("User #{username} does not exist. Creating it now.")
        create_response = send_request(http, uri_user, :put, user_body, headers)
        unless [200, 201].include?(create_response.code.to_i)
          raise "Failed to create user #{username}: #{create_response.code} - #{create_response.body}"
        end
        Chef::Log.info("User #{username} created successfully with roles: #{user_body[:roles].join(', ')}.")
      elsif user_response.code.to_i == 200
        current_user = JSON.parse(user_response.body)[username] rescue nil
        if current_user.nil? || current_user['roles'].sort != user_body[:roles].sort
          Chef::Log.info("User #{username} exists but roles differ. Updating it.")
          update_response = send_request(http, uri_user, :put, user_body, headers)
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
  end
  action :run
  sensitive true
end

if node['metadata']['elastic_stack']['enable_backup'] == 'true' && node['elastic_stack']['snapshot_storage_configured'] != 'true'
  execute 'Install S3 repository plugin' do
    command '/usr/share/elasticsearch/bin/elasticsearch-plugin install --batch repository-s3'
    not_if { ::File.exist?('/usr/share/elasticsearch/plugins/repository-s3') }
  end
  
  execute 'Add Snapshot repo credentials to Elasticsearch keystore' do
    command <<-EOF
      echo '#{node['metadata']['elastic_stack']['snapshot_storage_access_key']}' | /usr/share/elasticsearch/bin/elasticsearch-keystore add -f s3.client.snapshotrepo.access_key
      echo '#{node['metadata']['elastic_stack']['snapshot_storage_secret_key']}' | /usr/share/elasticsearch/bin/elasticsearch-keystore add -f s3.client.snapshotrepo.secret_key
    EOF
    sensitive true
    notifies :restart, 'service[elasticsearch]', :immediately
  end
  
  ruby_block 'wait_for_elasticsearch' do
    block do
      require 'net/http'
      require 'uri'
      require 'openssl'

      certs_dir = node['elastic_stack']['elasticsearch']['certs_dir']
      uri = URI.parse("https://127.0.0.1:9200")

      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_PEER
      http.ca_file = "#{certs_dir}/rootCA.crt"  # Root CA we created earlier

      30.times do |attempt|
        begin
          response = http.get('/')
          if response.code.to_i == 200
            Chef::Log.info("Elasticsearch is up and responding over HTTPS after #{attempt + 1} attempts.")
            break
          else
            Chef::Log.debug("Elasticsearch HTTPS check received #{response.code}, retrying...")
          end
        rescue => e
          Chef::Log.debug("Elasticsearch not ready yet (#{e.message})")
        end
        sleep 2
      end
    end
  end

  ruby_block 'Configure Snapshot repository' do
    block do
      require 'net/http'
      require 'uri'
      require 'json'
      require 'openssl'

      # Define the endpoint and credentials
      elastic_password = node['metadata']['elastic_stack']['elastic_super_password']
      certs_dir = node['elastic_stack']['elasticsearch']['certs_dir']
      protocol = 'https'
      uri = URI.parse("#{protocol}://127.0.0.1:9200/_snapshot/snapshot-repo")
      
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_PEER
      http.ca_file = "#{certs_dir}/rootCA.crt"

      snapshot_storage_uri_protocol = node['metadata']['elastic_stack']['snapshot_storage_uri'].start_with?('https') ? 'https' : 'http'
      snapshot_storage_uri_link = node['metadata']['elastic_stack']['snapshot_storage_uri'].sub(%r{^https?://}, '')
      snapshot_storage_bucket = node['metadata']['elastic_stack']['snapshot_storage_bucket']

      # Prepare the request
      request = Net::HTTP::Put.new(uri.path, { 'Content-Type' => 'application/json' })
      request.basic_auth('elastic', elastic_password)
      request.body = {
        type: 's3',
        settings: {
          bucket: snapshot_storage_bucket,
          client: 'snapshotrepo',
          endpoint: snapshot_storage_uri_link,
          path_style_access: 'true',
          protocol: snapshot_storage_uri_protocol
        }
      }.to_json

      # Execute the request
      response = http.request(request)

      # Handle the response
      if response.code.to_i == 200
        Chef::Log.info("Snapshot repository configured successfully.")
      else
        raise "Failed to configure Snapshot repository: #{response.code} - #{response.body}"
      end
    end
    sensitive true
    action :run
  end
  
  ruby_block 'Configure daily snapshot policy' do
    block do
      require 'net/http'
      require 'uri'
      require 'json'
      require 'openssl'

      # Define the endpoint and credentials
      elastic_password = node['metadata']['elastic_stack']['elastic_super_password']
      certs_dir = node['elastic_stack']['elasticsearch']['certs_dir']
      protocol = 'https'
      port = 9200
      uri = URI.parse("#{protocol}://127.0.0.1:#{port}/_slm/policy/daily-snapshots")
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_PEER
      http.ca_file = "#{certs_dir}/rootCA.crt"
      
      # Prepare the request
      request = Net::HTTP::Put.new(uri.path, { 'Content-Type' => 'application/json' })
      request.basic_auth('elastic', elastic_password)
      request.body = {
        schedule: '0 30 1 * * ?',
        name: '<daily-snap-{now/d}>',
        repository: 'snapshot-repo',
        config: {
          indices: ['*'],
          include_global_state: true
        },
        retention: {
          expire_after: '30d',
          min_count: 1,
          max_count: 30
        }
      }.to_json

      # Execute the request
      response = http.request(request)

      # Handle the response
      if response.code.to_i == 200
        Chef::Log.info("Daily snapshot policy configured successfully.")
      else
        raise "Failed to configure daily snapshot policy: #{response.code} - #{response.body}"
      end
    end
    sensitive true
    action :run
  end

  node.normal['elastic_stack']['snapshot_storage_configured'] = 'true'
  node.save
end
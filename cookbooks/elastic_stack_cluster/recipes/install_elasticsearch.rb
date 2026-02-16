configure_ssl = node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['elastic_stack_cluster']['use_pki_cert'] == 'true'
if node['metadata']['elastic_stack_cluster']['internal_dns'] && !node['metadata']['elastic_stack_cluster']['internal_dns'].empty?
  node.override['metadata']['elastic_stack_cluster']['domain'] = node['metadata']['elastic_stack_cluster']['internal_dns']
end
domain = node['metadata']['elastic_stack_cluster']['domain']
unique_id = node['metadata']['elastic_stack_cluster']['unique_id']
node_type = node['metadata']['elastic_stack_cluster']['node_type']
node_number = node['metadata']['elastic_stack_cluster']['node_number']
is_first_node = node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true'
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

# Remove previous elastic_stack_cluster entries from /etc/hosts
execute 'Remove domain entries from hosts' do
  command "sed -i '/\\.#{domain}$/d' /etc/hosts"
  action :run
end

ruby_block 'Wait for all Elastic stack cluster nodes' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    tries = 0
    all_nodes = []
    
    # Get cluster_size from metadata (default to 3 if not set)
    expected_es_nodes = (node['metadata']['elastic_stack_cluster']['cluster_size'] || '3').to_i
    expected_total_nodes = expected_es_nodes + 1  # ES nodes + 1 Kibana node
    
    until all_nodes.size >= expected_total_nodes || tries >= 60
      search_result = query.search(:node, "metadata_elastic_stack_cluster_unique_id:#{unique_id} OR metadata_elastic_stack_cluster_unique_id:#{unique_id}")
      all_nodes = search_result.first
      Chef::Log.info("Waiting for all Elastic nodes... found #{all_nodes.size}/#{expected_total_nodes}")
      sleep 10
      tries += 1
    end
    
    # Build hosts entries and discovery configuration
    hosts_entries = []
    discovery_seed_hosts = []
    initial_master_nodes = []
    kibana_ip = nil
    es_node_counter = 0
    
    all_nodes.each do |cluster_node|
      node_type = cluster_node['metadata']['elastic_stack_cluster']['node_type']
      node_ip = cluster_node['ipaddress']
      node_fqdn = cluster_node['fqdn']
      node_number = cluster_node['metadata']['elastic_stack_cluster']['node_number']
      
      if node_type == 'elasticsearch'
        es_node_counter += 1
        # Use node_number for hostname if available, otherwise use counter
        node_suffix = node_number || es_node_counter
        
        # Add to hosts file
        hosts_entries << "#{node_ip} es#{node_suffix}.#{domain}"
        
        # Add all three addressing options for discovery
        discovery_seed_hosts << "es#{node_suffix}.#{domain}"
        discovery_seed_hosts << node_fqdn
        discovery_seed_hosts << node_ip
        
        # For initial master nodes, use the domain names
        initial_master_nodes << "es#{node_suffix}.#{domain}"
        
      elsif node_type == 'kibana'
        hosts_entries << "#{node_ip} kibana.#{domain}"
        kibana_ip = node_ip
      end
    end
    
    node.run_state['hosts_entries'] = hosts_entries.sort.join("\n")
    node.run_state['discovery_seed_hosts'] = discovery_seed_hosts.sort.uniq
    node.run_state['initial_master_nodes'] = initial_master_nodes.sort
    node.run_state['kibana_ip'] = kibana_ip
  end
end

# Update /etc/hosts with cluster nodes
execute 'Add Elastic cluster hosts entries' do
  command lazy { "echo '#{node.run_state['hosts_entries']}' >> /etc/hosts" }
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
  # Certificates handling p.1
  log 'Checking provided certificates...'

  if is_first_node && node_type == 'elasticsearch'
    log 'Generating certificates using elasticsearch-certutil...'

    # Install unzip package if needed
    package 'unzip' do
      action :install
    end

    # Generate CA using elasticsearch-certutil
    bash 'Generate CA with elasticsearch-certutil' do
      user 'root'
      cwd certs_dir
      live_stream true
      environment({
        'ES_PATH_CONF' => '/etc/elasticsearch'
      })
      code <<-EOH
        set -e
        set -x
        
        # Generate CA
        /usr/share/elasticsearch/bin/elasticsearch-certutil ca \
          --out #{certs_dir}/elastic-stack-ca.p12 \
          --pass "" \
          --silent
        
        # Extract CA cert and key from PKCS12
        openssl pkcs12 -in #{certs_dir}/elastic-stack-ca.p12 -clcerts -nokeys -out #{certs_dir}/elastic-stack-ca.crt -passin pass:""
        openssl pkcs12 -in #{certs_dir}/elastic-stack-ca.p12 -nocerts -nodes -out #{certs_dir}/elastic-stack-ca.key -passin pass:""
        
        # Set proper ownership
        chown #{node['elastic_stack_cluster']['user']}:#{node['elastic_stack_cluster']['group']} elastic-stack-ca.*
        chmod 600 elastic-stack-ca.*
      EOH
      only_if { !::File.exist?("#{certs_dir}/elastic-stack-ca.p12") }
    end

    # Generate certificates using elasticsearch-certutil with wildcard
    bash 'Generate certificates with elasticsearch-certutil' do
      user 'root'
      cwd certs_dir
      live_stream true
      code lazy {
        <<-EOH
        set -e
        
        # Generate a random password for keystores
        KEYSTORE_PASSWORD=$(openssl rand -base64 32)
        echo "$KEYSTORE_PASSWORD" > #{certs_dir}/.keystore_password
        chmod 600 #{certs_dir}/.keystore_password
        
        /usr/share/elasticsearch/bin/elasticsearch-certutil cert \
          --ca #{certs_dir}/elastic-stack-ca.p12 \
          --ca-pass "" \
          --name elastic-stack \
          --dns "*.#{domain}" \
          --out #{certs_dir}/elastic-stack-cert.p12 \
          --pass "$KEYSTORE_PASSWORD"
        
        # Extract PEM certificates for compatibility
        openssl pkcs12 -in elastic-stack-cert.p12 -clcerts -nokeys -out elastic-stack.crt -passin pass:"$KEYSTORE_PASSWORD"
        openssl pkcs12 -in elastic-stack-cert.p12 -nocerts -nodes -out elastic-stack.key -passin pass:"$KEYSTORE_PASSWORD"
        
        # Create fullchain cert
        cat elastic-stack.crt elastic-stack-ca.crt > elastic-stack.fullchain.crt
        
        # Use the same certificate for all purposes (transport, HTTP)
        cp elastic-stack-cert.p12 elastic-transport-cert.p12
        cp elastic-stack-cert.p12 elastic-http-cert.p12
        
        # Note: Beats agents use elastic-stack-ca.crt for SSL verification (direct connection to ES)
        
        # Set proper ownership for all certificate files
        chown -R #{node['elastic_stack_cluster']['user']}:#{node['elastic_stack_cluster']['group']} .
        chmod 600 *.crt *.key *.p12
        EOH
      }
      only_if { !::File.exist?("#{certs_dir}/elastic-stack.fullchain.crt") }
    end

    ruby_block 'Store certificates in node attributes' do
      block do
        require 'base64'    
        
        # Store keystore password
        if ::File.exist?("#{certs_dir}/.keystore_password")
          node.normal['shared']['keystore_password'] = ::File.read("#{certs_dir}/.keystore_password").strip
        end
        
        # Store CA certificate
        if ::File.exist?("#{certs_dir}/elastic-stack-ca.crt")
          node.normal['shared']['ca'] = ::File.read("#{certs_dir}/elastic-stack-ca.crt")
        end
        
        if ::File.exist?("#{certs_dir}/elastic-stack.fullchain.crt")
          node.normal['shared']['fullchain'] = ::File.read("#{certs_dir}/elastic-stack.fullchain.crt")
        end
        
        if ::File.exist?("#{certs_dir}/elastic-stack.key")
          node.normal['shared']['private_key'] = ::File.read("#{certs_dir}/elastic-stack.key")
        end
        
        # Store both keystore types (base64 encoded)
        if ::File.exist?("#{certs_dir}/elastic-transport-cert.p12")
          transport_p12 = ::File.read("#{certs_dir}/elastic-transport-cert.p12")
          node.normal['shared']['transport_p12_keystore'] = Base64.strict_encode64(transport_p12)
        end
        
        if ::File.exist?("#{certs_dir}/elastic-http-cert.p12")
          http_p12 = ::File.read("#{certs_dir}/elastic-http-cert.p12")
          node.normal['shared']['http_p12_keystore'] = Base64.strict_encode64(http_p12)
        end
        
        # Backward compatibility
        if ::File.exist?("#{certs_dir}/elastic-stack-cert.p12")
          p12_content = ::File.read("#{certs_dir}/elastic-stack-cert.p12")
          node.normal['shared']['p12_keystore'] = Base64.strict_encode64(p12_content)
        end
        
        node.normal['shared']['certs_ready'] = 'true'
        node.save
      end
      only_if { ::File.exist?("#{certs_dir}/elastic-stack-ca.crt") }
    end
    
    # Add keystore passwords to Elasticsearch secure keystore (first node)
    bash 'Add SSL keystore passwords to Elasticsearch keystore' do
      user 'root'
      code <<-EOH
        KEYSTORE_PASSWORD=$(cat #{certs_dir}/.keystore_password)
        
        # Add transport SSL keystore password (for inter-node communication)
        echo "$KEYSTORE_PASSWORD" | /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f xpack.security.transport.ssl.keystore.secure_password
        echo "$KEYSTORE_PASSWORD" | /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f xpack.security.transport.ssl.truststore.secure_password
        
        # Add HTTP SSL keystore password (for client connections)
        echo "$KEYSTORE_PASSWORD" | /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f xpack.security.http.ssl.keystore.secure_password
        echo "$KEYSTORE_PASSWORD" | /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f xpack.security.http.ssl.truststore.secure_password
        
        # Set proper ownership
        chown elasticsearch:elasticsearch /etc/elasticsearch/elasticsearch.keystore
        chmod 660 /etc/elasticsearch/elasticsearch.keystore
      EOH
      only_if { ::File.exist?("#{certs_dir}/.keystore_password") }
      not_if { `grep -q xpack.security.transport.ssl.keystore.secure_password /etc/elasticsearch/elasticsearch.keystore 2>/dev/null; echo $?`.strip == '0' }
    end
  else
    # Waiting certs to be ready
    ruby_block 'Waiting certs to be ready...' do
      block do
        require 'chef/search/query'
        query = Chef::Search::Query.new
        tries = 0
        node_certs_ready = ''
        until node_certs_ready == 'true' || tries >= 30 
          Chef::Log.info "Waiting for certificates to be ready..."
          sleep 10
          tries += 1
          certs_node = query.search(:node, "metadata_elastic_stack_cluster_unique_id:#{unique_id} AND metadata_elastic_stack_cluster_is_first_node:true").first
          node_certs_ready = certs_node.first['shared']['certs_ready'] rescue ''
        end
        node.run_state['certs_node'] = certs_node.first
        Chef::Log.info "Certificates are ready for node #{node['metadata']['elastic_stack_cluster']['node_number']}"
      end
    end

    file "#{certs_dir}/elastic-stack-ca.crt" do
      content lazy { node.run_state['certs_node']['shared']['ca'] }
      owner node['elastic_stack_cluster']['user']
      group node['elastic_stack_cluster']['group']
      mode '0600'
      action :create
      only_if { !::File.exist?("#{certs_dir}/elastic-stack-ca.crt") }
    end

    file "#{certs_dir}/elastic-stack.fullchain.crt" do
      content lazy { node.run_state['certs_node']['shared']['fullchain'] }
      owner node['elastic_stack_cluster']['user']
      group node['elastic_stack_cluster']['group']
      mode '0600'
      action :create
      only_if { !::File.exist?("#{certs_dir}/elastic-stack.fullchain.crt") }
    end

    file "#{certs_dir}/elastic-stack.key" do
      content lazy { node.run_state['certs_node']['shared']['private_key'] }
      owner node['elastic_stack_cluster']['user']
      group node['elastic_stack_cluster']['group']
      mode '0600'
      action :create
      only_if { !::File.exist?("#{certs_dir}/elastic-stack.key") }
    end

    # Create PKCS12 keystores from shared certificates
    ruby_block 'Create PKCS12 keystores from shared data' do
      block do
        require 'base64'
        certs_node = node.run_state['certs_node']
        
        # Create transport keystore
        if certs_node['shared']['transport_p12_keystore']
          transport_p12_content = Base64.decode64(certs_node['shared']['transport_p12_keystore'])
          ::File.write("#{certs_dir}/elastic-transport-cert.p12", transport_p12_content, mode: 'wb')
          ::File.chmod(0600, "#{certs_dir}/elastic-transport-cert.p12")
        end
        
        # Create HTTP keystore  
        if certs_node['shared']['http_p12_keystore']
          http_p12_content = Base64.decode64(certs_node['shared']['http_p12_keystore'])
          ::File.write("#{certs_dir}/elastic-http-cert.p12", http_p12_content, mode: 'wb')
          ::File.chmod(0600, "#{certs_dir}/elastic-http-cert.p12")
        end
        
        # Backward compatibility keystore
        if certs_node['shared']['p12_keystore']
          p12_content = Base64.decode64(certs_node['shared']['p12_keystore'])
          ::File.write("#{certs_dir}/elastic-stack-cert.p12", p12_content, mode: 'wb')
          ::File.chmod(0600, "#{certs_dir}/elastic-stack-cert.p12")
        end
      end
      only_if { node.run_state['certs_node'] && node.run_state['certs_node']['shared'] }
    end
    
    # Set proper ownership for keystore files
    bash 'Set ownership for keystores' do
      user 'root'
      cwd certs_dir
      code <<-EOH
        chown #{node['elastic_stack_cluster']['user']}:#{node['elastic_stack_cluster']['group']} *.p12 2>/dev/null || true
        chmod 600 *.p12 2>/dev/null || true
      EOH
      only_if { ::Dir.glob("#{certs_dir}/*.p12").any? }
    end
    
    # Store shared certificates in node attributes for non-first nodes
    ruby_block 'Store shared certs in node attributes' do
      block do
        if node.run_state['certs_node'] && node.run_state['certs_node']['shared']
          node.normal['shared'] = {} unless node.normal['shared']
          node.normal['shared']['ca'] = node.run_state['certs_node']['shared']['ca']
          node.normal['shared']['certs_ready'] = 'true'
          node.save
          Chef::Log.info("Stored and saved shared certificates in node attributes for node #{node['metadata']['elastic_stack_cluster']['node_number']}")
        end
      end
      action :run
    end
    
    # Store keystore password from first node
    file "#{certs_dir}/.keystore_password" do
      content lazy { node.run_state['certs_node']['shared']['keystore_password'] }
      owner 'root'
      group 'root'
      mode '0600'
      action :create
      only_if { node.run_state['certs_node'] && node.run_state['certs_node']['shared'] && node.run_state['certs_node']['shared']['keystore_password'] }
    end
    
    # Add passwords to Elasticsearch keystore for SSL certificates (non-first nodes)
    bash 'Add SSL keystore passwords to Elasticsearch keystore' do
      user 'root'
      code <<-EOH
        KEYSTORE_PASSWORD=$(cat #{certs_dir}/.keystore_password)
        
        # Add transport SSL keystore password
        echo "$KEYSTORE_PASSWORD" | /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f xpack.security.transport.ssl.keystore.secure_password
        echo "$KEYSTORE_PASSWORD" | /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f xpack.security.transport.ssl.truststore.secure_password
        
        # Add HTTP SSL keystore password
        echo "$KEYSTORE_PASSWORD" | /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f xpack.security.http.ssl.keystore.secure_password
        echo "$KEYSTORE_PASSWORD" | /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f xpack.security.http.ssl.truststore.secure_password
        
        # Set proper ownership
        chown elasticsearch:elasticsearch /etc/elasticsearch/elasticsearch.keystore
        chmod 660 /etc/elasticsearch/elasticsearch.keystore
      EOH
      only_if { ::File.exist?("#{certs_dir}/.keystore_password") }
      not_if { `grep -q xpack.security.transport.ssl.keystore.secure_password /etc/elasticsearch/elasticsearch.keystore 2>/dev/null; echo $?`.strip == '0' }
    end

    log "Certificates are ready for node #{node['metadata']['elastic_stack_cluster']['node_number']}"
  end

  # Certificates handling p.2
  # PKCS12 keystore is already generated by elasticsearch-certutil above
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

  vault_certificates "es#{node['metadata']['elastic_stack_cluster']['node_number']}.#{domain}" do
    certificate_type 'subdomain'
    pki_server_uri lazy { node.run_state['vault_pki_url'] }
    access_token lazy { node.run_state['vault_pki_token'] }
    fqdn "es#{node['metadata']['elastic_stack_cluster']['node_number']}.#{domain}"
    alt_names ["es#{node['metadata']['elastic_stack_cluster']['node_number']}.#{domain}"]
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

  # bash 'Generate keystores from Vault PKI certificates' do
  #   user 'root'
  #   cwd certs_dir
  #   live_stream true
  #   code <<-EOH
  #     set -e
      
  #     # Generate a random password for keystores
  #     KEYSTORE_PASSWORD=$(openssl rand -base64 32)
  #     echo "$KEYSTORE_PASSWORD" > #{certs_dir}/.keystore_password
  #     chmod 600 #{certs_dir}/.keystore_password
      
  #     # Create fullchain cert (vault_certificates already created elastic-stack.crt and elastic-stack.key)
  #     # Add newline between certificate and CA
  #     cat elastic-stack.crt > elastic-stack.fullchain.crt
  #     echo "" >> elastic-stack.fullchain.crt
  #     cat elastic-stack-ca.crt >> elastic-stack.fullchain.crt
  #     echo "" >> elastic-stack.fullchain.crt
      
  #     # Create PKCS12 keystore with fullchain (certificate + CA chain)
  #     # This includes both the node cert and the CA, so it can be used as both keystore and truststore
  #     openssl pkcs12 -export \
  #       -in elastic-stack.fullchain.crt \
  #       -inkey elastic-stack.key \
  #       -out elastic-stack-cert.p12 \
  #       -name elastic-stack \
  #       -passout pass:"$KEYSTORE_PASSWORD"
      
  #     # Use the same certificate file for all purposes (contains cert+key+CA)
  #     # This mirrors the self-signed cert approach which works correctly
  #     cp elastic-stack-cert.p12 elastic-transport-cert.p12
  #     cp elastic-stack-cert.p12 elastic-http-cert.p12
      
  #     # Note: Beats agents use elastic-stack-ca.crt for SSL verification (direct connection to ES)
      
  #     # Set proper ownership for all certificate files
  #     chown -R #{node['elastic_stack_cluster']['user']}:#{node['elastic_stack_cluster']['group']} .
  #     chmod 600 *.crt *.key *.p12
  #   EOH
  #   only_if { !::File.exist?("#{certs_dir}/elastic-stack.fullchain.crt") }
  # end
  
  # Add keystore passwords to Elasticsearch secure keystore (for PKI certs)
  # bash 'Add SSL keystore passwords to Elasticsearch keystore for PKI' do
  #   user 'root'
  #   code <<-EOH
  #     KEYSTORE_PASSWORD=$(cat #{certs_dir}/.keystore_password)
      
  #     # Add transport SSL keystore and truststore passwords (for inter-node communication)
  #     echo "$KEYSTORE_PASSWORD" | /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f xpack.security.transport.ssl.keystore.secure_password
  #     echo "$KEYSTORE_PASSWORD" | /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f xpack.security.transport.ssl.truststore.secure_password
      
  #     # Add HTTP SSL keystore and truststore passwords (for client connections)
  #     echo "$KEYSTORE_PASSWORD" | /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f xpack.security.http.ssl.keystore.secure_password
  #     echo "$KEYSTORE_PASSWORD" | /usr/share/elasticsearch/bin/elasticsearch-keystore add -x -f xpack.security.http.ssl.truststore.secure_password
      
  #     # Set proper ownership
  #     chown elasticsearch:elasticsearch /etc/elasticsearch/elasticsearch.keystore
  #     chmod 660 /etc/elasticsearch/elasticsearch.keystore
  #   EOH
  #   only_if { ::File.exist?("#{certs_dir}/.keystore_password") }
  #   not_if { `grep -q xpack.security.transport.ssl.keystore.secure_password /etc/elasticsearch/elasticsearch.keystore 2>/dev/null; echo $?`.strip == '0' }
  # end
end

# COMMENTED OUT - Logstash temporarily disabled
# ruby_block 'Store monitoring data in node attributes' do
#   block do
#     monitoring_server_name = node['metadata']['elastic_stack_cluster']['monitoring_server_name']
#     if monitoring_server_name && !monitoring_server_name.empty?
#       is_first_node = node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true'
#       
#       node.normal['monitoring'] = {} unless node.normal['monitoring']
#       node.normal['monitoring']['logstash'] = {} unless node.normal['monitoring']['logstash']
#       
#       if is_first_node
#         # Node 1: Read from file and store in attributes
#         certs_dir = node['elastic_stack_cluster']['certs_dir']
#         ca_file = "#{certs_dir}/elastic-stack-ca.crt"
#         
#         if ::File.exist?(ca_file)
#           node.normal['monitoring']['logstash']['ca'] = ::File.read(ca_file)
#           node.normal['monitoring']['logstash_server_name'] = monitoring_server_name
#           node.save
#           Chef::Log.info("Node 1: Stored monitoring CA certificate in node attributes from file")
#         else
#           Chef::Log.warn("Node 1: CA certificate file not found at #{ca_file}")
#         end
#       else
#         # Nodes 2 and 3: Read from node 1's attributes via search
#         if node.run_state['certs_node'] && node.run_state['certs_node']['shared'] && node.run_state['certs_node']['shared']['ca']
#           node.normal['monitoring']['logstash']['ca'] = node.run_state['certs_node']['shared']['ca']
#           node.normal['monitoring']['logstash_server_name'] = monitoring_server_name
#           node.save
#           Chef::Log.info("Node #{node['metadata']['elastic_stack_cluster']['node_number']}: Stored monitoring CA certificate from node 1 attributes")
#         else
#           Chef::Log.warn("Node #{node['metadata']['elastic_stack_cluster']['node_number']}: CA certificate not found in node 1 attributes")
#         end
#       end
#     end
#   end
#   action :run
# end

file '/etc/cinc/.es_configured' do
  content "Elasticsearch configuration created at #{Time.now}"
  owner 'root'
  group 'root'
  mode '0644'
  action :nothing
end

template '/etc/elasticsearch/elasticsearch.yml' do
  source 'elasticsearch.yml.erb'
  owner 'elasticsearch'
  group 'elasticsearch'
  mode '0644'
  variables(
    cluster_name: node['elastic_stack_cluster']['cluster_name'],
    node_name: "es#{node['metadata']['elastic_stack_cluster']['node_number']}.#{domain}",
    path_data: node['elastic_stack_cluster']['data_dir'],
    path_repo: node['elastic_stack_cluster']['snapshots_repo_dir'],
    network_host: node['ipaddress'],
    http_port: node['elastic_stack_cluster']['port'],
    discovery_seed_hosts: lazy { node.run_state['discovery_seed_hosts'] },
    initial_master_nodes: lazy { node.run_state['initial_master_nodes'] },
    security_enabled: node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true',
    pem_provided: use_pki_cert,
    security_transport_ssl_enabled: node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true',
    security_transport_ssl_verification_mode: 'certificate',
    security_transport_ssl_certificate: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack.crt",
    security_transport_ssl_key: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack.key",
    security_transport_ssl_certificate_authorities: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack-ca.crt",
    security_transport_ssl_keystore_path: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-transport-cert.p12",
    security_transport_ssl_truststore_path: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-transport-cert.p12",
    security_http_ssl_enabled: node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true',
    security_http_ssl_certificate: "#{node['elastic_stack_cluster']['certs_dir']}/elastic-stack.crt",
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
  not_if { ::File.exist?('/etc/cinc/.es_configured') }
  notifies :create, 'file[/etc/cinc/.es_configured]', :immediately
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

    30.times do |attempt|
      begin
        # Check basic connectivity first using simple GET to root
        response = client[:http].get('/')
        
        # Accept both 200 (no security) and 401 (security enabled, needs auth) as "ready" states
        if response.code.to_i == 200
          Chef::Log.info("Elasticsearch cluster node is up and responding (#{protocol}) after #{attempt + 1} attempts.")
          break
        elsif response.code.to_i == 401
          Chef::Log.info("Elasticsearch cluster node is up and responding with security (#{protocol}) after #{attempt + 1} attempts.")
          # 401 means security is working and cluster is ready for password setup
          break
        else
          Chef::Log.debug("Elasticsearch cluster check received #{response.code}, retrying...")
        end
      rescue => e
        Chef::Log.debug("Elasticsearch cluster not ready yet (#{e.message})")
      end
      sleep 15
    end
  end
  only_if { node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true' }
end

# Set Elastic superuser password (Run Only Once on Node 1)
ruby_block 'set elastic password' do
  block do
    require 'json'
    
    # Get the desired elastic password from metadata
    elastic_password = node['metadata']['elastic_stack_cluster']['elastic_super_password']
    url = ElasticsearchHTTP.build_url(node)
    bin_dir = node['elastic_stack_cluster']['bin_dir']
    
    Chef::Log.info("Setting password for elastic user using elasticsearch-reset-password")
    
    # Step 1: Auto-generate a password using elasticsearch-reset-password
    Chef::Log.info("Step 1: Auto-generating bootstrap password...")
    auto_command = "#{bin_dir}/elasticsearch-reset-password -u elastic -b --auto --url #{url} 2>&1"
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
  only_if { node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true' }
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
  only_if { node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true' }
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
  only_if { node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true' }
  only_if { ::File.exist?('/etc/elasticsearch/elastic_password_set') }
  not_if { ::File.exist?('/etc/elasticsearch/kibana_admin_created') }
end

# Generate beats_setup password if not provided (only on first node)
ruby_block 'generate_beats_setup_password' do
  block do
    require 'securerandom'
    
    # Check if beats_setup_password is provided in metadata
    beats_setup_password = node['metadata']['elastic_stack_cluster']['beats_setup_password']
    
    if beats_setup_password.nil? || beats_setup_password.empty?
      # Generate a secure random password
      generated_password = SecureRandom.alphanumeric(24)
      node.normal['elastic_stack_cluster']['beats_setup_password_generated'] = generated_password
      node.save
      Chef::Log.info("Generated beats_setup password (not provided in metadata)")
    else
      # Use the provided password
      node.normal['elastic_stack_cluster']['beats_setup_password_generated'] = beats_setup_password
      node.save
      Chef::Log.info("Using beats_setup password from metadata")
    end
  end
  action :run
  only_if { node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true' }
  only_if { node['metadata']['elastic_stack_cluster']['configure_as_monitoring_service'] == 'true' }
  only_if { ::File.exist?('/etc/elasticsearch/kibana_admin_created') }
  not_if { ::File.exist?('/etc/elasticsearch/.additional_users_created') }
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
        cluster: ['monitor', 'manage_ilm'],
        indices: [
          { names: ['metricbeat-*', 'filebeat-*', 'heartbeat-*', 'auditbeat-*'], privileges: ['manage'] }
        ]
      },
      'beats_writer' => {
        cluster: ['monitor', 'read_ilm'],
        indices: [
          { names: ['metricbeat-*', 'filebeat-*', 'heartbeat-*', 'auditbeat-*'], privileges: ['create_doc', 'auto_configure'] }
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
    
    # Add beats_writer and beats_setup only if configured as monitoring service
    if node['metadata']['elastic_stack_cluster']['configure_as_monitoring_service'] == 'true'
      users['beats_writer'] = {
        password: node['metadata']['elastic_stack_cluster']['beats_writer_password'],
        roles: ['beats_writer']
      }
      
      # Use generated password (either from metadata or auto-generated)
      users['beats_setup'] = {
        password: node['elastic_stack_cluster']['beats_setup_password_generated'],
        roles: ['beats_setup', 'kibana_admin', 'ingest_admin']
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
  only_if { node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true' }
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
    only_if { node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true' }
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
    only_if { node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true' }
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
    only_if { node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true' }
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
    only_if { node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true' }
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
    only_if { node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true' }
  end

  file '/etc/elasticsearch/snapshot_policy_configured' do
    content "Configured at #{Time.now}"
    owner 'elasticsearch'
    group 'elasticsearch'
    mode '0644'
    action :create
    only_if { node['metadata']['elastic_stack_cluster']['is_first_node'] == 'true' }
  end

  node.normal['elastic_stack_cluster']['snapshot_storage_configured'] = 'true'
  node.save
end
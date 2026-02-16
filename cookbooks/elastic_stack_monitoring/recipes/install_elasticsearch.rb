configure_ssl = node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true'
domain = node['metadata']['elastic_stack_monitoring']['domain']
unique_id = node['metadata']['elastic_stack_monitoring']['unique_id']
certs_dir = node['elastic_stack_monitoring']['certs_dir']
node_id = node['metadata']['elastic_stack_monitoring']['node_id']

node.normal['shared'] = {}

# On node 1, check if certs directory exists and is not empty
if node_id == '1'
  if ::Dir.exist?(certs_dir) && !::Dir.empty?(certs_dir)
    Chef::Log.info("Node 1: Certificates directory exists and is not empty")
  else
    node.normal['shared']['certs_ready'] = 'false'
    Chef::Log.info("Node 1: Certificates directory missing or empty, setting certs_ready to false")
  end
else
  node.normal['shared']['certs_ready'] = 'false'
end

node.save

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

if node['metadata']['elastic_stack_monitoring']['add_data_volume'] == 'true'
  mount_path node['elastic_stack_monitoring']['data_dir'] do
    device node['elastic_stack_monitoring']['add_data_volume_device']
    fstype 'ext4'
    owner 'elasticsearch'
    group 'elasticsearch'
    mount_options 'defaults'
    action :mount
  end
else
  directory node['elastic_stack_monitoring']['data_dir'] do
    mode '0700'
    owner 'elasticsearch'
    group 'elasticsearch'
    action :create
    recursive true
  end
end

# Create snapshots repository directory
directory node['elastic_stack_monitoring']['snapshots_repo_dir'] do
  mode '0755'
  owner 'elasticsearch'
  group 'elasticsearch'
  action :create
  recursive true
end

# Remove previous elastic_stack_monitoring entries from /etc/hosts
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
    until all_nodes.size >= 3 || tries >= 60  # Wait for at least 3 nodes (2 ES + 1 Kibana)
      search_result = query.search(:node, "metadata_elastic_stack_monitoring_unique_id:#{unique_id} OR metadata_elastic_stack_monitoring_unique_id:#{unique_id}")
      all_nodes = search_result.first
      Chef::Log.info("Waiting for all Elastic nodes... found #{all_nodes.size}/3")
      sleep 10
      tries += 1
    end
    
    # Build hosts entries and discovery configuration
    hosts_entries = []
    discovery_seed_hosts = []
    initial_master_nodes = []
    kibana_ip = nil
    
    all_nodes.each do |cluster_node|
      cluster_node_id = cluster_node['metadata']['elastic_stack_monitoring']['node_id']
      node_ip = cluster_node['ipaddress']
      node_fqdn = cluster_node['fqdn']
      
      if cluster_node_id.to_i <= 2
        # Add to hosts file
        hosts_entries << "#{node_ip} es#{cluster_node_id}.#{domain}"
        
        # Add all three addressing options for discovery
        discovery_seed_hosts << "es#{cluster_node_id}.#{domain}"
        discovery_seed_hosts << node_fqdn
        discovery_seed_hosts << node_ip
        
        # For initial master nodes, use the domain names
        initial_master_nodes << "es#{cluster_node_id}.#{domain}"
        
      elsif cluster_node_id.to_i == 3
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
package ['elasticsearch', 'unzip'] do
  action :install
end

# Fix ownership of /var/lib/elasticsearch immediately after package installation
directory '/var/lib/elasticsearch' do
  owner 'elasticsearch'
  group 'elasticsearch'
  mode '0700'
  recursive true
  action :create
end

# SSL configuration if enabled
directory node['elastic_stack_monitoring']['certs_dir'] do 
  owner 'elasticsearch'
  group 'elasticsearch'
  mode '0700'
  action :create
  recursive true
end

if node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true'
  # Certificates handling p.1
  log 'Checking provided certificates...'

  node_id = node['metadata']['elastic_stack_monitoring']['node_id']
  certs_dir = node['elastic_stack_monitoring']['certs_dir']

  if node_id == '1'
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
        chown #{node['elastic_stack_monitoring']['user']}:#{node['elastic_stack_monitoring']['group']} elastic-stack-ca.*
        chmod 600 elastic-stack-ca.*
      EOH
      only_if { !::File.exist?("#{certs_dir}/elastic-stack-ca.p12") }
    end
    
    # Generate instances.yml configuration
    ruby_block 'prepare cluster nodes info' do
      block do
        require 'chef/search/query'
        query = Chef::Search::Query.new
        
        # Get all nodes in the cluster
        search_result = query.search(:node, "metadata_elastic_stack_monitoring_unique_id:#{unique_id}")
        all_nodes = search_result.first
        
        cluster_nodes = []
        kibana_node = nil
        
        all_nodes.each do |cluster_node|
          cluster_node_id = cluster_node['metadata']['elastic_stack_monitoring']['node_id']
          
          if cluster_node_id.to_i <= 2
            # Elasticsearch nodes - only 2 nodes
            cluster_nodes << {
              'node_id' => cluster_node_id,
              'ipaddress' => cluster_node['ipaddress'],
              'fqdn' => cluster_node['fqdn']
            }
          elsif cluster_node_id.to_i == 3
            # Kibana node
            kibana_node = {
              'ipaddress' => cluster_node['ipaddress'],
              'fqdn' => cluster_node['fqdn']
            }
          end
        end
        
        # Sort cluster nodes by node_id
        cluster_nodes.sort_by! { |n| n['node_id'].to_i }
        
        node.run_state['cluster_nodes'] = cluster_nodes
        node.run_state['kibana_node'] = kibana_node
      end
    end

    template "#{certs_dir}/instances.yml" do
      source 'instances.yml.erb'
      owner node['elastic_stack_monitoring']['user']
      group node['elastic_stack_monitoring']['group']
      mode '0600'
      sensitive true
      variables(
        domain: domain,
        cluster_nodes: lazy { node.run_state['cluster_nodes'] },
        kibana_node: lazy { node.run_state['kibana_node'] },
        public_ips: node['metadata']['elastic_stack_monitoring']['public_ips'] ? 
                   node['metadata']['elastic_stack_monitoring']['public_ips'].split(',') : nil,
        public_hostnames: node['metadata']['elastic_stack_monitoring']['public_hostnames'] ? 
                         node['metadata']['elastic_stack_monitoring']['public_hostnames'].split(',') : nil,
        kibana_public_ip: node['metadata']['elastic_stack_monitoring']['kibana_public_ip'],
        kibana_public_hostname: node['metadata']['elastic_stack_monitoring']['kibana_public_hostname']
      )
      action :create
    end

    # Generate certificates using elasticsearch-certutil
    bash 'Generate certificates with elasticsearch-certutil' do
      user 'root'
      cwd certs_dir
      live_stream true
      code <<-EOH
        set -e
        /usr/share/elasticsearch/bin/elasticsearch-certutil cert \
          --ca #{certs_dir}/elastic-stack-ca.p12 \
          --ca-pass "" \
          --in #{certs_dir}/instances.yml \
          --out #{certs_dir}/elastic-stack-certs.zip \
          --pass ""
        
        # Extract certificates
        unzip -o elastic-stack-certs.zip
        
        # Fix ownership immediately after extraction
        chown -R #{node['elastic_stack_monitoring']['user']}:#{node['elastic_stack_monitoring']['group']} .
        
        # Extract PEM certificates from HTTP certificate for compatibility
        if [ -d "elastic-http" ]; then
          cd elastic-http
          openssl pkcs12 -in *.p12 -clcerts -nokeys -out ../elastic-stack.crt -passin pass:""
          openssl pkcs12 -in *.p12 -nocerts -nodes -out ../elastic-stack.key -passin pass:""
          cd ..
        fi
        
        # Create fullchain cert
        if [ -f "elastic-stack.crt" ]; then
          cat elastic-stack.crt elastic-stack-ca.crt > elastic-stack.fullchain.crt
        fi
        
        # Copy PKCS12 files for Elasticsearch (one certificate for all nodes)
        # Transport keystore (for inter-node communication)
        cp elastic-transport/elastic-transport.p12 elastic-transport-cert.p12 2>/dev/null || true
        
        # HTTP keystore (for client connections)  
        cp elastic-http/elastic-http.p12 elastic-http-cert.p12 2>/dev/null || true
        
        # Backward compatibility - use HTTP cert as default
        cp elastic-http/elastic-http.p12 elastic-stack-cert.p12 2>/dev/null || true
        
        # Set proper ownership for all certificate files
        chown -R #{node['elastic_stack_monitoring']['user']}:#{node['elastic_stack_monitoring']['group']} .
        chmod 600 *.crt *.key *.p12
      EOH
      only_if { !::File.exist?("#{certs_dir}/elastic-stack.fullchain.crt") }
    end

    ruby_block 'Store certificates in node attributes' do
      block do
        require 'base64'
        
        node.normal['shared']['ca'] = ::File.read("#{certs_dir}/elastic-stack-ca.crt")
        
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
    
    # Generate separate CA and certificate for Beats-to-Logstash communication
    bash 'generate beats logstash CA and certificate' do
      cwd certs_dir
      code <<-EOH
        # Generate separate CA for Beats-Logstash
        openssl genrsa -out beats-logstash-ca.key 4096
        openssl req -x509 -new -nodes \
          -key beats-logstash-ca.key \
          -sha256 -days 3650 \
          -out beats-logstash-ca.crt \
          -subj "/CN=Beats-Logstash-CA"
        
        # Generate Logstash server certificate request
        openssl req -new -newkey rsa:4096 -nodes \
          -keyout beats-logstash.key \
          -out beats-logstash.csr \
          -subj "/CN=logstash-server"
        
        # Sign with Beats-Logstash CA
        openssl x509 -req \
          -in beats-logstash.csr \
          -CA beats-logstash-ca.crt \
          -CAkey beats-logstash-ca.key \
          -CAcreateserial \
          -out beats-logstash.crt \
          -days 1095
        
        # Create fullchain (certificate + CA) for Logstash
        cat beats-logstash.crt beats-logstash-ca.crt > beats-logstash-fullchain.crt
        
        # Cleanup
        rm -f beats-logstash.csr beats-logstash-ca.srl
        
        # Set proper ownership
        chown #{node['elastic_stack_monitoring']['user']}:#{node['elastic_stack_monitoring']['group']} beats-logstash*
        chmod 600 beats-logstash.key beats-logstash-ca.key
        chmod 644 beats-logstash.crt beats-logstash-ca.crt beats-logstash-fullchain.crt
      EOH
      only_if { !::File.exist?("#{certs_dir}/beats-logstash.crt") }
    end
    
    # Re-run the node attributes storage to include Beats-Logstash certs
    ruby_block 'Update node attributes with Beats-Logstash certificates' do
      block do
        # Store Beats-Logstash fullchain certificate if it exists
        if ::File.exist?("#{certs_dir}/beats-logstash-fullchain.crt")
          node.normal['shared']['beats_logstash_cert'] = ::File.read("#{certs_dir}/beats-logstash-fullchain.crt")
        end
        
        if ::File.exist?("#{certs_dir}/beats-logstash.key")
          node.normal['shared']['beats_logstash_key'] = ::File.read("#{certs_dir}/beats-logstash.key")
        end
        
        node.save
      end
      only_if { ::File.exist?("#{certs_dir}/beats-logstash-fullchain.crt") }
    end
    
    ruby_block 'Store Beats-Logstash certificates in monitoring attributes' do
      block do
        monitoring_server_name = node['metadata']['elastic_stack_monitoring']['monitoring_server_name']
        
        # Share Beats-Logstash CA certificate (separate from Elasticsearch CA)
        node.normal['monitoring']['logstash']['ca'] = ::File.read("#{certs_dir}/beats-logstash-ca.crt")
        node.normal['monitoring']['logstash']['server_name'] = monitoring_server_name
        node.normal['monitoring']['logstash']['hosts'] = []
        
        # Build Logstash hosts list and /etc/hosts entries
        require 'chef/search/query'
        query = Chef::Search::Query.new
        search_result = query.search(:node, "metadata_elastic_stack_monitoring_unique_id:#{unique_id}")
        all_nodes = search_result.first
        
        logstash_hosts = []
        hosts_entries = []
        all_nodes.each do |cluster_node|
          cluster_node_id = cluster_node['metadata']['elastic_stack_monitoring']['node_id']
          if cluster_node_id.to_i <= 2
            node_ip = cluster_node['ipaddress']
            node_hostname = "es#{cluster_node_id}.#{domain}"
            logstash_hosts << "#{node_hostname}:5044"
            hosts_entries << "#{node_ip} #{node_hostname}"
          end
        end
        
        node.normal['monitoring']['logstash']['hosts'] = logstash_hosts.sort
        node.normal['monitoring']['logstash']['beats_writer_password'] = node['metadata']['elastic_stack_monitoring']['beats_writer_password']
        node.normal['monitoring']['logstash']['hosts_entry'] = hosts_entries.sort.join("\n")
        node.save
        
        Chef::Log.info("Beats-Logstash CA certificate stored for monitoring server: #{monitoring_server_name}")
      end
      only_if { ::File.exist?("#{certs_dir}/beats-logstash-fullchain.crt") }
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
          certs_node = query.search(:node, "metadata_elastic_stack_monitoring_unique_id:#{unique_id} AND metadata_elastic_stack_monitoring_node_id:1").first
          node_certs_ready = certs_node.first['shared']['certs_ready'] rescue ''
        end
        node.run_state['certs_node'] = certs_node.first
        Chef::Log.info "Certificates are ready for node#{node_id}"
      end
    end

    file "#{certs_dir}/elastic-stack-ca.crt" do
      content lazy { node.run_state['certs_node']['shared']['ca'] }
      owner node['elastic_stack_monitoring']['user']
      group node['elastic_stack_monitoring']['group']
      mode '0600'
      action :create
      only_if { !::File.exist?("#{certs_dir}/elastic-stack-ca.crt") }
    end

    file "#{certs_dir}/elastic-stack.fullchain.crt" do
      content lazy { node.run_state['certs_node']['shared']['fullchain'] }
      owner node['elastic_stack_monitoring']['user']
      group node['elastic_stack_monitoring']['group']
      mode '0600'
      action :create
      only_if { !::File.exist?("#{certs_dir}/elastic-stack.fullchain.crt") }
    end

    file "#{certs_dir}/elastic-stack.key" do
      content lazy { node.run_state['certs_node']['shared']['private_key'] }
      owner node['elastic_stack_monitoring']['user']
      group node['elastic_stack_monitoring']['group']
      mode '0600'
      action :create
      only_if { !::File.exist?("#{certs_dir}/elastic-stack.key") }
    end
    
    # Copy Beats-Logstash fullchain certificate from node 1
    file "#{certs_dir}/beats-logstash-fullchain.crt" do
      content lazy { node.run_state['certs_node']['shared']['beats_logstash_cert'] }
      owner node['elastic_stack_monitoring']['user']
      group node['elastic_stack_monitoring']['group']
      mode '0644'
      action :create
      not_if { ::File.exist?("#{certs_dir}/beats-logstash-fullchain.crt") && ::File.size("#{certs_dir}/beats-logstash-fullchain.crt") > 0 }
    end
    
    file "#{certs_dir}/beats-logstash.key" do
      content lazy { node.run_state['certs_node']['shared']['beats_logstash_key'] }
      owner node['elastic_stack_monitoring']['user']
      group node['elastic_stack_monitoring']['group']
      mode '0600'
      action :create
      not_if { ::File.exist?("#{certs_dir}/beats-logstash.key") && ::File.size("#{certs_dir}/beats-logstash.key") > 0 }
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
        chown #{node['elastic_stack_monitoring']['user']}:#{node['elastic_stack_monitoring']['group']} *.p12 2>/dev/null || true
        chmod 600 *.p12 2>/dev/null || true
      EOH
      only_if { ::Dir.glob("#{certs_dir}/*.p12").any? }
    end

    log "Certificates are ready for node #{node_id}"
  end

  # Certificates handling p.2
  # PKCS12 keystore is already generated by elasticsearch-certutil above
end

# Ensure proper ownership of Elasticsearch directories
bash 'Fix Elasticsearch directory ownership' do
  code <<-EOH
    chown -R elasticsearch:elasticsearch /var/lib/elasticsearch
    chown -R elasticsearch:elasticsearch /etc/elasticsearch
    chown -R elasticsearch:elasticsearch #{node['elastic_stack_monitoring']['data_dir']}
    chown -R elasticsearch:elasticsearch #{node['elastic_stack_monitoring']['certs_dir']}
  EOH
  only_if { ::Dir.exist?('/var/lib/elasticsearch') || ::Dir.exist?('/etc/elasticsearch') }
end

# Render elasticsearch.yml from template
template '/etc/elasticsearch/elasticsearch.yml' do
  source 'elasticsearch.yml.erb'
  owner 'elasticsearch'
  group 'elasticsearch'
  mode '0644'
  variables(
    cluster_name: node['elastic_stack_monitoring']['cluster_name'],
    node_name: "es#{node['metadata']['elastic_stack_monitoring']['node_id']}.#{domain}",
    path_data: node['elastic_stack_monitoring']['data_dir'],
    path_repo: node['elastic_stack_monitoring']['snapshots_repo_dir'],
    network_host: node['ipaddress'],
    http_port: node['elastic_stack_monitoring']['port'],
    discovery_seed_hosts: lazy { node.run_state['discovery_seed_hosts'] },
    initial_master_nodes: lazy { node.run_state['initial_master_nodes'] },
    security_enabled: node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true',
    security_transport_ssl_enabled: node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true',
    security_transport_ssl_verification_mode: 'certificate',
    security_transport_ssl_keystore_path: "#{node['elastic_stack_monitoring']['certs_dir']}/elastic-transport-cert.p12",
    security_transport_ssl_truststore_path: "#{node['elastic_stack_monitoring']['certs_dir']}/elastic-transport-cert.p12",
    security_http_ssl_enabled: node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true',
    security_http_ssl_keystore_path: "#{node['elastic_stack_monitoring']['certs_dir']}/elastic-http-cert.p12",
    security_http_ssl_truststore_path: "#{node['elastic_stack_monitoring']['certs_dir']}/elastic-http-cert.p12"
  )
end

service 'elasticsearch' do
  action [:enable, :start]
end

# Open firewall ports for Elasticsearch on RHEL
if node['platform_family'] == 'rhel'
  execute 'Open Elasticsearch ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=9200/tcp
    firewall-cmd --permanent --add-port=9300/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end

  execute 'Add SELinux port exceptions for Elasticsearch' do
    command <<-EOF
    semanage port -a -t http_port_t -p tcp 9200 || semanage port -m -t http_port_t -p tcp 9200
    semanage port -a -t http_port_t -p tcp 9300 || semanage port -m -t http_port_t -p tcp 9300
    EOF
    action :run
    only_if { `getenforce`.chomp != 'Disabled' }
  end
end

# Wait for Elasticsearch to be ready (only on node 1)
ruby_block 'wait_for_elasticsearch_cluster' do
  block do
    require 'net/http'
    require 'uri'
    require 'openssl'

    certs_dir = node['elastic_stack_monitoring']['certs_dir']
    
    # Determine protocol based on SSL configuration
    http_ssl_enabled = node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true'
    protocol = http_ssl_enabled ? 'https' : 'http'
    port = node['elastic_stack_monitoring']['port']
    uri = URI.parse("#{protocol}://#{node['ipaddress']}:#{port}")

    http = Net::HTTP.new(uri.host, uri.port)
    
    if http_ssl_enabled
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_NONE  # For self-signed certificates
      # Alternatively, for proper certificate verification:
      # http.ca_file = "#{certs_dir}/elastic-stack-ca.crt"
      # http.verify_mode = OpenSSL::SSL::VERIFY_PEER
    end

    30.times do |attempt|
      begin
        # Check basic connectivity first
        response = http.get('/')
        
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
  only_if { node['metadata']['elastic_stack_monitoring']['node_id'] == '1' }
end

# Generate Elastic Passwords (Run Only Once on Node 1)
ruby_block 'generate elastic passwords' do
  block do
    # Check if HTTP SSL is enabled
    http_ssl_enabled = node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true'
    
    if http_ssl_enabled
      # For HTTPS clusters with proper HTTP SSL
      Chef::Log.info("Setting up passwords for HTTPS-enabled cluster")
      
      # Set ES_JAVA_OPTS to disable SSL verification for this command only
      ENV['ES_JAVA_OPTS'] = '-Dcom.sun.net.ssl.checkRevocation=false -Dtrust_all_cert=true'
      
      command = "#{node['elastic_stack_monitoring']['bin_dir']}/elasticsearch-setup-passwords auto --batch --url https://#{node['ipaddress']}:#{node['elastic_stack_monitoring']['port']}"
    else
      # For HTTP clusters (even with transport SSL enabled)
      Chef::Log.info("Setting up passwords for HTTP cluster (transport SSL may be enabled)")
      command = "#{node['elastic_stack_monitoring']['bin_dir']}/elasticsearch-setup-passwords auto --batch --url http://#{node['ipaddress']}:#{node['elastic_stack_monitoring']['port']}"
    end
    
    output = `#{command}`
    
    # Clear the ENV variable after use
    ENV.delete('ES_JAVA_OPTS') if http_ssl_enabled
    
    raise 'Failed to run elasticsearch-setup-passwords' unless $?.success?

    # Parse the output to extract the elastic password
    elastic_password = output.match(/PASSWORD elastic = (\S+)/)[1]
    raise 'Failed to extract elastic password from output' if elastic_password.nil?

    # Store the elastic password in the Chef run state and share it
    node.run_state['bootstrap_password'] = elastic_password
    node.normal['shared'] ||= {}
    node.normal['shared']['bootstrap_password'] = elastic_password
    node.save
    Chef::Log.info("Elastic bootstrap password generated and shared across cluster.")

    # Create a marker file to indicate passwords have been generated
    ::File.write('/etc/elasticsearch/passwords_initialized', "elastic:#{elastic_password}")
  end
  action :run
  only_if { node['metadata']['elastic_stack_monitoring']['node_id'] == '1' }
  not_if { ::File.exist?('/etc/elasticsearch/passwords_initialized') }
end

ruby_block 'set elastic password' do
  block do
    require 'net/http'
    require 'uri'
    require 'json'
    require 'openssl'

    # Retrieve the bootstrap password from shared data or marker file
    bootstrap_password = if node.run_state['bootstrap_password']
                           node.run_state['bootstrap_password']
                         elsif node['shared'] && node['shared']['bootstrap_password']
                           node['shared']['bootstrap_password']
                         else
                           ::File.read('/etc/elasticsearch/passwords_initialized').match(/elastic:(\S+)/)[1]
                         end

    # Define the endpoint and credentials
    http_ssl_enabled = node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true'
    protocol = http_ssl_enabled ? 'https' : 'http'
    port = node['elastic_stack_monitoring']['port']
    uri = URI.parse("#{protocol}://#{node['ipaddress']}:#{port}/_security/user/elastic/_password")
    http = Net::HTTP.new(uri.host, uri.port)
    
    if http_ssl_enabled
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_NONE  # For self-signed certificates
    end

    # Prepare the request
    request = Net::HTTP::Post.new(uri.path, { 'Content-Type' => 'application/json' })
    request.basic_auth('elastic', bootstrap_password)
    request.body = { password: node['metadata']['elastic_stack_monitoring']['elastic_super_password'] }.to_json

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
  only_if { node['metadata']['elastic_stack_monitoring']['node_id'] == '1' }
  only_if { ::File.exist?('/etc/elasticsearch/passwords_initialized') }
  not_if { ::File.exist?('/etc/elasticsearch/elastic_password_set') }
end

ruby_block 'verify elastic password' do
  block do
    require 'net/http'
    require 'uri'
    require 'json'
    require 'openssl'

    # Define the endpoint and credentials
    http_ssl_enabled = node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true'
    protocol = http_ssl_enabled ? 'https' : 'http'
    port = node['elastic_stack_monitoring']['port']
    uri = URI.parse("#{protocol}://#{node['ipaddress']}:#{port}/_security/_authenticate")
    http = Net::HTTP.new(uri.host, uri.port)
    
    if http_ssl_enabled
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_NONE  # For self-signed certificates
    end

    # Prepare the request
    request = Net::HTTP::Get.new(uri.path)
    request.basic_auth('elastic', node['metadata']['elastic_stack_monitoring']['elastic_super_password'])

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
  only_if { node['metadata']['elastic_stack_monitoring']['node_id'] == '1' }
end

ruby_block 'create_metrics_component_template' do
  block do
    require 'net/http'
    require 'uri'
    require 'json'
    require 'openssl'

    # Define the endpoint and credentials
    http_ssl_enabled = node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true'
    protocol = http_ssl_enabled ? 'https' : 'http'
    port = node['elastic_stack_monitoring']['port']
    uri = URI.parse("#{protocol}://#{node['ipaddress']}:#{port}/_component_template/metrics-fix-filesystem-pct")
    http = Net::HTTP.new(uri.host, uri.port)
    
    if http_ssl_enabled
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_NONE
    end

    # Prepare the request
    request = Net::HTTP::Put.new(uri.path, { 'Content-Type' => 'application/json' })
    request.basic_auth('elastic', node['metadata']['elastic_stack_monitoring']['elastic_super_password'])
    request.body = {
      "template" => {
        "mappings" => {
          "properties" => {
            "system" => {
              "properties" => {
                "filesystem" => {
                  "properties" => {
                    "used" => {
                      "properties" => {
                        "pct" => { "type" => "float" }
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }.to_json

    # Make the request
    response = http.request(request)
    unless [200, 201].include?(response.code.to_i)
      raise "Failed to create component template: #{response.code} - #{response.body}"
    end

    Chef::Log.info("Component template 'metrics-fix-filesystem-pct' created successfully.")
  end
  action :run
  only_if { node['metadata']['elastic_stack_monitoring']['node_id'] == '1' }
end

ruby_block 'create_metrics_index_template' do
  block do
    require 'net/http'
    require 'uri'
    require 'json'
    require 'openssl'

    # Define the endpoint and credentials
    http_ssl_enabled = node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true'
    protocol = http_ssl_enabled ? 'https' : 'http'
    port = node['elastic_stack_monitoring']['port']
    uri = URI.parse("#{protocol}://#{node['ipaddress']}:#{port}/_index_template/metrics")
    http = Net::HTTP.new(uri.host, uri.port)
    
    if http_ssl_enabled
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_NONE
    end

    # Prepare the request
    request = Net::HTTP::Put.new(uri.path, { 'Content-Type' => 'application/json' })
    request.basic_auth('elastic', node['metadata']['elastic_stack_monitoring']['elastic_super_password'])
    request.body = {
      "index_patterns" => ["metrics-*"],
      "composed_of" => [
        "metrics-fix-filesystem-pct",
        "metrics-mappings",
        "data-streams-mappings",
        "metrics-settings"
      ],
      "priority" => 100,
      "version" => 2,
      "data_stream" => { "hidden" => false },
      "allow_auto_create" => true
    }.to_json

    # Make the request
    response = http.request(request)
    unless [200, 201].include?(response.code.to_i)
      raise "Failed to create index template: #{response.code} - #{response.body}"
    end

    Chef::Log.info("Index template 'metrics' created successfully.")
  end
  action :run
  only_if { node['metadata']['elastic_stack_monitoring']['node_id'] == '1' }
end

ruby_block 'create_roles_and_users_cluster' do
  block do
    require 'net/http'
    require 'uri'
    require 'json'
    require 'openssl'
    require 'base64'

    elastic_password = node['metadata']['elastic_stack_monitoring']['elastic_super_password']
    http_ssl_enabled = node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true'
    protocol = http_ssl_enabled ? 'https' : 'http'
    port = node['elastic_stack_monitoring']['port']
    uri_base = "#{protocol}://#{node['ipaddress']}:#{port}/_security"

    http = Net::HTTP.new(node['ipaddress'], port)
    if http_ssl_enabled
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_NONE  # For self-signed certificates
    end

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

    # --- Users definitions ---
    # Generate random password for logstash_internal user
    require 'securerandom'
    logstash_password = node['elastic_stack_monitoring']['logstash_password'] || SecureRandom.alphanumeric(24)
    
    # Store generated password
    node.normal['elastic_stack_monitoring']['logstash_password'] = logstash_password
    node.save
    
    # Create custom roles first
    roles = {
      'logstash_writer' => {
        cluster: ['manage_index_templates', 'monitor', 'manage_ilm'],
        indices: [
          {
            names: ['logstash-*', 'filebeat-*', 'metricbeat-*', 'auditbeat-*', 'logs-*-audit', 'logs-*-default', 'metrics-*'],
            privileges: ['write', 'create', 'create_index', 'manage', 'manage_ilm']
          }
        ]
      }
    }
    
    roles.each do |role_name, role_body|
      uri_role = URI("#{uri_base}/role/#{role_name}")
      
      Chef::Log.info("Creating or updating role #{role_name}.")
      role_response = send_request(http, uri_role, :put, role_body, headers)
      unless [200, 201].include?(role_response.code.to_i)
        raise "Failed to create role #{role_name}: #{role_response.code} - #{role_response.body}"
      end
      Chef::Log.info("Role #{role_name} created/updated successfully.")
    end
    
    # Custom users with roles
    users = {
      'kibana_admin' => {
        password: node['metadata']['elastic_stack_monitoring']['kibana_admin_password'],
        roles: ['superuser']
      },
      'kibana_viewer' => {
        password: node['metadata']['elastic_stack_monitoring']['kibana_viewer_password'],
        roles: ['kibana_user', 'monitoring_user']
      },
      'logstash_internal' => {
        password: logstash_password,
        roles: ['logstash_writer', 'logstash_system']
      },
      'beats_writer' => {
        password: node['metadata']['elastic_stack_monitoring']['beats_writer_password'],
        roles: ['beats_admin', 'kibana_admin', 'ingest_admin']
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

    # Store beats_writer_password in monitoring attributes for external nodes to fetch
    node.normal['monitoring']['beats_writer_password'] = node['metadata']['elastic_stack_monitoring']['beats_writer_password']
    node.save
    
    # Create a marker file to indicate users have been created
    ::File.write('/etc/elasticsearch/.users_created', 'Users and roles created successfully')
    
    Chef::Log.info("beats_writer password stored in monitoring attributes for external nodes")
  end
  action :run
  only_if { node['metadata']['elastic_stack_monitoring']['node_id'] == '1' }
  not_if { ::File.exist?('/etc/elasticsearch/.users_created') }
end

if node['metadata']['elastic_stack_monitoring']['enable_backup'] == 'true' && node['elastic_stack_monitoring']['snapshot_storage_configured'] != 'true'
  execute 'Install S3 repository plugin' do
    command '/usr/share/elasticsearch/bin/elasticsearch-plugin install --batch repository-s3'
    not_if { ::File.exist?('/usr/share/elasticsearch/plugins/repository-s3') }
  end
  
  execute 'Add Snapshot repo credentials to Elasticsearch keystore' do
    command <<-EOF
      echo '#{node['metadata']['elastic_stack_monitoring']['snapshot_storage_access_key']}' | /usr/share/elasticsearch/bin/elasticsearch-keystore add -f s3.client.snapshotrepo.access_key
      echo '#{node['metadata']['elastic_stack_monitoring']['snapshot_storage_secret_key']}' | /usr/share/elasticsearch/bin/elasticsearch-keystore add -f s3.client.snapshotrepo.secret_key
    EOF
    sensitive true
    notifies :restart, 'service[elasticsearch]', :immediately
  end
  
  ruby_block 'Configure Snapshot repository' do
    block do
      require 'net/http'
      require 'uri'
      require 'json'
      require 'openssl'

      # Define the endpoint and credentials
      elastic_password = node['metadata']['elastic_stack_monitoring']['elastic_super_password']
      http_ssl_enabled = node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true'
      protocol = http_ssl_enabled ? 'https' : 'http'
      port = node['elastic_stack_monitoring']['port']
      uri = URI.parse("#{protocol}://#{node['ipaddress']}:#{port}/_snapshot/snapshot-repo")
      http = Net::HTTP.new(uri.host, uri.port)
      
      if http_ssl_enabled
        http.use_ssl = true
        http.verify_mode = OpenSSL::SSL::VERIFY_NONE  # For self-signed certificates
      end

      snapshot_storage_uri_protocol = node['metadata']['elastic_stack_monitoring']['snapshot_storage_uri'].start_with?('https') ? 'https' : 'http'
      snapshot_storage_uri_link = node['metadata']['elastic_stack_monitoring']['snapshot_storage_uri'].sub(%r{^https?://}, '')
      snapshot_storage_bucket = node['metadata']['elastic_stack_monitoring']['snapshot_storage_bucket']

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
    only_if { node['metadata']['elastic_stack_monitoring']['node_id'] == '1' }
    action :run
  end
  
  ruby_block 'Configure daily snapshot policy' do
    block do
      require 'net/http'
      require 'uri'
      require 'json'
      require 'openssl'

      # Define the endpoint and credentials
      elastic_password = node['metadata']['elastic_stack_monitoring']['elastic_super_password']
      http_ssl_enabled = node['metadata']['elastic_stack_monitoring']['configure_ssl'] == 'true'
      protocol = http_ssl_enabled ? 'https' : 'http'
      port = node['elastic_stack_monitoring']['port']
      uri = URI.parse("#{protocol}://#{node['ipaddress']}:#{port}/_slm/policy/daily-snapshots")
      http = Net::HTTP.new(uri.host, uri.port)
      
      if http_ssl_enabled
        http.use_ssl = true
        http.verify_mode = OpenSSL::SSL::VERIFY_NONE  # For self-signed certificates
      end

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
    only_if { node['metadata']['elastic_stack_monitoring']['node_id'] == '1' }
    action :run
  end

  node.normal['elastic_stack_monitoring']['snapshot_storage_configured'] = 'true'
  node.save
end
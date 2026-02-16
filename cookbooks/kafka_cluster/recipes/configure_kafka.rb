#
# Cookbook:: kafka-install
# Recipe:: kafka
#
# Copyright:: 2024, The Authors, All Rights Reserved.

uid = node['metadata']['kafka_node']['unique_id']
node_id = node['metadata']['kafka_node']['node_id']
keystore_password = node['metadata']['kafka_node']['keystore_password']
domain = node['metadata']['kafka_node']['domain']
use_pki_cert = node['metadata']['kafka_node']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['kafka_node']['vault_service_name']

domain_provided = domain != '-'

if domain_provided
  log "Using provided domain: #{domain}"
else
  log "Using default domain: kafka<i>.<uid>.local"
  domain = "#{uid}.local"
end

log "Use PKI Certificate: #{use_pki_cert ? 'YES' : 'NO'}"

(1..3).each do |i|
  node.normal['nodes_dns'][i.to_s] = "kafka0#{i}.#{domain}"
end

log 'Wait all Kafka nodes ready to be configured...'

ruby_block 'Wait all Kafka nodes ready to be configured...' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    tries = 0
    all_nodes = []
    until all_nodes.size == 3 || tries >= 30
      search_result = query.search(:node, "roles:kafka_node AND metadata_kafka_node_unique_id:#{uid}")
      all_nodes = search_result.first
      Chef::Log.info("Waiting for all kafka nodes... found #{all_nodes.size}/3")
      sleep 10
      tries += 1
    end
    hosts_entries = all_nodes.map do |n|
      node_id = n.dig('metadata', 'kafka_node', 'node_id')
      ip = n['ipaddress']
      "#{ip} #{node['nodes_dns'][node_id]}"
    end
    ip_list = hosts_entries.join("\n")
    Chef::Log.info("Kafka cluster /etc/hosts entries:\n#{ip_list}")
    node.run_state['new_hosts'] = ip_list
    
    # Extract IP addresses for SAN certificate
    kafka_ips = all_nodes.map { |n| n['ipaddress'] }.compact.sort
    node.run_state['kafka_ips'] = kafka_ips
    Chef::Log.info("Kafka cluster IP addresses for SAN: #{kafka_ips.join(', ')}")
  end
end

file '/etc/hosts' do
  content lazy {
    hosts_content = ::File.read('/etc/hosts')
    ip_list = node.run_state['new_hosts']
    hosts_content = hosts_content.gsub(/^.*kafka[123].*$/,'')
    hosts_content + "\n# Kafka cluster nodes\n" + ip_list + "\n"
  }
  owner 'root'
  group 'root'
  mode '0644'
  action :create
  only_if { !::File.read('/etc/hosts').include?('# Kafka cluster nodes') }
end

# Certificates handling p.1
log 'Checking provided certificates...'

# Setup PKI certificates if enabled
if use_pki_cert
  ruby_block 'Retrieve Vault PKI credentials for Kafka' do
    block do
      extend Eporch2::Helpers
      vault_details = find_vault_pki_service(vault_service_name)
      node.run_state['vault_pki_token'] = vault_details[:token]
      node.run_state['vault_pki_url'] = vault_details[:url]
      Chef::Log.info("Using Vault PKI server at #{vault_details[:url]}")
    end
    action :run
  end

  # Get hostname for this node
  hostname = node['nodes_dns'][node_id]
  
  # Retrieve Kafka mTLS certificate from Vault PKI
  vault_certificates "kafka#{node_id}-#{domain}" do
    certificate_type 'subdomain'
    pki_server_uri lazy { node.run_state['vault_pki_url'] }
    access_token lazy { node.run_state['vault_pki_token'] }
    fqdn hostname
    output_dir "#{node['kafka']['dir']}/ssl"
    cert_filename 'kafka.crt'
    key_filename 'kafka.key'
    ca_filename 'kafka-ca.crt'
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    action :create
  end

  # Create fullchain certificate
  file "#{node['kafka']['dir']}/ssl/kafka.fullchain.crt" do
    content lazy {
      cert = ::File.read("#{node['kafka']['dir']}/ssl/kafka.crt")
      ca = ::File.read("#{node['kafka']['dir']}/ssl/kafka-ca.crt")
      # Ensure proper newline separation between certificates
      cert = cert.strip + "\n" unless cert.end_with?("\n")
      ca = ca.strip + "\n" unless ca.end_with?("\n")
      cert + ca
    }
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    action :create
    not_if { ::File.exist?("#{node['kafka']['dir']}/ssl/certs_configured_pki") }
  end

  # Create marker file to indicate PKI certificates are configured
  file "#{node['kafka']['dir']}/ssl/certs_configured_pki" do
    content "PKI Certificates configured at #{Time.now}"
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0644'
    action :create
  end

  log 'Kafka PKI certificates configured from Vault'
end

if node_id == '1' && !use_pki_cert
  log 'Generating self-signed certificates...'

  # Generate CA key and cert (if not exist)
  bash 'Generate CA cert and key' do
    user node['kafka']['user']
    group node['kafka']['group']
    cwd "#{node['kafka']['dir']}/ssl"
    live_stream true
    # sensitive true
    code <<-EOH
      set -e
      openssl req -new -x509 -nodes \
        -keyout kafka-ca.key \
        -out kafka-ca.crt \
        -days 3650 \
        -subj "/CN=KafkaClusterCA"
    EOH
    only_if { !::File.exist?("#{node['kafka']['dir']}/ssl/kafka-ca.key") }
  end
  
  # Generate san.cnf
  template "#{node['kafka']['dir']}/ssl/openssl-san-kafka.cnf" do
    source 'openssl-san-kafka.cnf.erb'
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    sensitive true
    variables(
      domain: domain,
      ip_addresses: lazy { node.run_state['kafka_ips'] }
    )
    action :create
    only_if { !::File.exist?("#{node['kafka']['dir']}/ssl/openssl-san-kafka.cnf") }
  end

  # Generate certs for Kafka nodes
  bash 'Generate kafka cert and key' do
    user node['kafka']['user']
    group node['kafka']['group']
    cwd "#{node['kafka']['dir']}/ssl"
    live_stream true
    # sensitive true
    code <<-EOH
      set -e
      openssl req -newkey rsa:2048 -nodes \
        -keyout kafka.key \
        -out kafka.csr \
        -config openssl-san-kafka.cnf

      openssl x509 -req \
        -in kafka.csr \
        -CA kafka-ca.crt \
        -CAkey kafka-ca.key \
        -CAcreateserial \
        -out kafka.crt \
        -days 365 \
        -extensions v3_req \
        -extfile openssl-san-kafka.cnf

      cat kafka.crt kafka-ca.crt > kafka.fullchain.crt
    EOH
    only_if { !::File.exist?("#{node['kafka']['dir']}/ssl/kafka.fullchain.crt") }
  end

  ruby_block 'Store certificates in node attributes' do
    block do
      node.normal['shared']['ca'] = ::File.read("#{node['kafka']['dir']}/ssl/kafka-ca.crt")
      node.normal['shared']['fullchain'] = ::File.read("#{node['kafka']['dir']}/ssl/kafka.fullchain.crt")
      node.normal['shared']['private_key'] = ::File.read("#{node['kafka']['dir']}/ssl/kafka.key")
      node.normal['shared']['certs_ready'] = 'true'
      node.save
    end
    only_if { ::File.exist?("#{node['kafka']['dir']}/ssl/kafka.fullchain.crt") }
  end
elsif !use_pki_cert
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
        certs_node = query.search(:node, "roles:kafka_node AND metadata_kafka_node_unique_id:#{uid} AND metadata_kafka_node_node_id:1").first
        node_certs_ready = certs_node.first['shared']['certs_ready']
      end
      node.run_state['certs_node'] = certs_node.first
      Chef::Log.info "Certificates are ready for node#{node_id}"
    end
  end

  file "#{node['kafka']['dir']}/ssl/kafka-ca.crt" do
    content lazy { node.run_state['certs_node']['shared']['ca'] }
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    action :create
    only_if { !::File.exist?("#{node['kafka']['dir']}/ssl/kafka-ca.crt") }
  end

  file "#{node['kafka']['dir']}/ssl/kafka.fullchain.crt" do
    content lazy { node.run_state['certs_node']['shared']['fullchain'] }
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    action :create
    only_if { !::File.exist?("#{node['kafka']['dir']}/ssl/kafka.fullchain.crt") }
  end

  file "#{node['kafka']['dir']}/ssl/kafka.key" do
    content lazy { node.run_state['certs_node']['shared']['private_key'] }
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    action :create
    only_if { !::File.exist?("#{node['kafka']['dir']}/ssl/kafka.key") }
  end

  log "Certificates are ready for node #{node_id}"
end

# Certificates handling p.2

# Generate keystore and truststore for Kafka from PKI or self-signed certificates
bash "Generate PKCS12 keystore from certificates" do
  user node['kafka']['user']
  group node['kafka']['group']
  cwd "#{node['kafka']['dir']}/ssl"
  live_stream true
  # sensitive true
  code <<-EOH
    set -e
    openssl pkcs12 -export \
      -in kafka.fullchain.crt \
      -inkey kafka.key \
      -name kafka \
      -out kafka.p12 \
      -passout pass:#{keystore_password}
  EOH
  only_if { !::File.exist?("#{node['kafka']['dir']}/ssl/kafka.p12") }
end

# Import PKCS12 into JKS keystore
bash "Import PKCS12 into JKS" do
  user node['kafka']['user']
  group node['kafka']['group']
  cwd "#{node['kafka']['dir']}/ssl"
  live_stream true
  # sensitive true
  code <<-EOH
    set -e
    keytool -importkeystore \
      -deststorepass #{keystore_password} \
      -destkeypass #{keystore_password} \
      -destkeystore kafka.keystore.jks \
      -srckeystore kafka.p12 \
      -srcstoretype PKCS12 \
      -srcstorepass #{keystore_password} \
      -alias kafka
  EOH
  only_if { !::File.exist?("#{node['kafka']['dir']}/ssl/kafka.keystore.jks") }
end

# Create truststore with CA if not exists
bash "Import PKCS12 into JKS" do
  user node['kafka']['user']
  group node['kafka']['group']
  cwd "#{node['kafka']['dir']}/ssl"
  live_stream true
  # sensitive true
  code <<-EOH
    set -e
    keytool -import -trustcacerts -alias CARoot \
      -file kafka-ca.crt \
      -keystore kafka.truststore.jks \
      -storepass #{keystore_password} \
      -noprompt
  EOH
  only_if { !::File.exist?("#{node['kafka']['dir']}/ssl/kafka.truststore.jks") }
end


# Cluster data handling

if node_id == '1'
  log 'Generating cluster_id...'
  bash 'Generating cluster_id...' do
    user node['kafka']['user']
    group node['kafka']['group']
    cwd  node['kafka']['dir']
    code <<-EOH
      set -e
      KAFKA_CLUSTER_ID="$(./bin/kafka-storage.sh random-uuid)"
      if [ -z "$KAFKA_CLUSTER_ID" ]; then
        echo "Error: Failed to generate cluster ID" >&2
        exit 1
      fi
      echo -n "$KAFKA_CLUSTER_ID" > ./kafka_cluster_id.txt
    EOH
    live_stream true
    not_if { ::File.exist?("#{node['kafka']['dir']}/kafka_cluster_id.txt") && !::File.zero?("#{node['kafka']['dir']}/kafka_cluster_id.txt") }
  end

  ruby_block 'Store cluster_id in node' do
    block do
      kafka_cluster_id = ::File.read("#{node['kafka']['dir']}/kafka_cluster_id.txt").strip
      Chef::Log.info("ClusterID for node is #{kafka_cluster_id}")
      node.normal['shared']['cluster_id'] = kafka_cluster_id
      node.normal['shared']['cid_ready'] = 'true'
      node.save
    end
  end
else
  log 'Getting cluster_id...'
  ruby_block 'Getting cluster_id...' do
    block do
      require 'chef/search/query'
      query = Chef::Search::Query.new
      tries = 0
      node_cid_ready = nil
      until node_cid_ready == 'true' || tries >= 30 
        Chef::Log.info "Waiting for cluster_id to be shared..."
        sleep 10
        tries += 1
        certs_node = query.search(:node, "roles:kafka_node AND metadata_kafka_node_unique_id:#{uid} AND metadata_kafka_node_node_id:1").first
        node_cid_ready = certs_node.first['shared']['cid_ready']
      end
      node.run_state['cluster_id'] = certs_node.first['shared']['cluster_id']
      Chef::Log.info "ClusterID is ready: #{node_id}"
    end
  end

  file "#{node['kafka']['dir']}/kafka_cluster_id.txt" do
    content lazy { node.run_state['cluster_id'] }
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    action :create
    only_if { !::File.exist?("#{node['kafka']['dir']}/kafka_cluster_id.txt") }
  end
  
  log "ClusterID are ready for node #{node_id}"

  kafka_cluster_id = if File.exist?("#{node['kafka']['dir']}/kafka_cluster_id.txt")
    File.read("#{node['kafka']['dir']}/kafka_cluster_id.txt")
  end
end

# Create Kafka config 

if node['platform_family'] == 'rhel'
  execute 'Open ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=9092/tcp
    firewall-cmd --permanent --add-port=9093/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end

  execute 'Add SELinux port exceptions for Kafka' do
    command <<-EOF
    semanage port -a -t http_port_t -p tcp 9092 || semanage port -m -t http_port_t -p tcp 9092
    semanage port -a -t http_port_t -p tcp 9093 || semanage port -m -t http_port_t -p tcp 9093
    EOF
    action :run
    only_if { `getenforce`.chomp != 'Disabled' }
  end
end

template node['kafka']['dir'] + '/config/kraft/server.properties' do   
  source 'server.properties.erb'
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0600'
  sensitive true
  action :create
  variables(
    kafka_logdir: node['kafka']['logdir'],
    kafka_node: node['nodes_dns'][node_id],
    kafka_node_id: node_id,
    kafka_node_1_dns: "#{node['nodes_dns']['1']}",
    kafka_node_2_dns: "#{node['nodes_dns']['2']}",
    kafka_node_3_dns: "#{node['nodes_dns']['3']}",
    kafka_pw: "#{node['metadata']['kafka_node']['keystore_password']}",
    kafka_ssldir: "#{node['kafka']['dir']}/ssl"
  )
  notifies :restart, 'systemd_unit[kafka.service]', :delayed
end

template node['kafka']['dir'] + '/ssl/client.properties' do   
    source 'client.properties.erb'
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    sensitive true
    action :create
    variables(
      kafka_node_1_dns: "#{node['nodes_dns']['1']}",
      kafka_node_2_dns: "#{node['nodes_dns']['2']}",
      kafka_node_3_dns: "#{node['nodes_dns']['3']}",
      kafka_pw: "#{node['metadata']['kafka_node']['keystore_password']}",
      kafka_ssldir: "#{node['kafka']['dir']}/ssl"
    )
    notifies :restart, 'systemd_unit[kafka.service]', :delayed
end
  
# Create logs storage - use lazy evaluation to read the cluster ID at convergence time
bash 'create_storage_for_logs' do
  user node['kafka']['user']
  group node['kafka']['group']
  cwd  node['kafka']['dir']
  code lazy { 
    cluster_id = ::File.read("#{node['kafka']['dir']}/kafka_cluster_id.txt").strip
    "./bin/kafka-storage.sh format -t #{cluster_id} -c ./config/kraft/server.properties"
  }
  only_if { ::File.exist?("#{node['kafka']['dir']}/kafka_cluster_id.txt") }
  not_if { ::File.exist?("#{node['kafka']['logdir']}/meta.properties") }
end

# Secure SSL files
execute 'chmod_ssl_files' do
  command "chmod 600 #{node['kafka']['dir']}/ssl/*"
  only_if { Dir.glob("#{node['kafka']['dir']}/ssl/*").any? }
end

# Ensure Kafka bin scripts have execute permissions
execute 'set_kafka_bin_permissions' do
  command "chmod +x #{node['kafka']['dir']}/bin/*.sh"
  only_if { Dir.exist?("#{node['kafka']['dir']}/bin") }
end

systemd_unit 'kafka.service' do
  content({ 
    Unit: {
      Description: 'kafka-server',
    },
    Service: {
      Type: 'simple',
      User: node['kafka']['user'],
      ExecStart: "/bin/sh -c \'#{node['kafka']['dir']}/bin/kafka-server-start.sh #{node['kafka']['dir']}/config/kraft/server.properties > #{node['kafka']['dir']}/kafka.log 2>&1\'",
      ExecStop: "#{node['kafka']['dir']}/bin/kafka-server-stop.sh",
      Restart: 'always',
      RestartSec: '10', 
    },
    Install: {
      WantedBy: 'multi-user.target',
    } 
  })
  action [:create, :enable, :start]
end


#
# Cookbook:: kafka-install
# Recipe:: kafka
#
# Copyright:: 2024, The Authors, All Rights Reserved.

unique_id = node['metadata']['kafka_node']['unique_id']
node_id = node['metadata']['kafka_node']['node_id']
hostname = node['metadata']['kafka_node']['hostname']
domain = node['metadata']['kafka_node']['domain']
keystore_password = node['metadata']['kafka_node']['keystore_password']
use_pki_cert = node['metadata']['kafka_node']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['kafka_node']['vault_service_name']

# Generate Kafka cluster UUID from unique_id (formatted as base64url without padding)
require 'base64'
kafka_uuid = Base64.urlsafe_encode64([unique_id].pack('H*')).delete('=')

log "Kafka node configuration: node_id=#{node_id}, domain=#{domain}, use_pki_cert=#{use_pki_cert}, cluster_uuid=#{kafka_uuid}"

# Populate Kafka cluster data from cluster_data resource
ruby_block 'populate_kafka_cluster_data' do
  block do
    cluster_nodes = node.run_state['kafka_cluster_nodes']
    
    # Build brokers list for Kafka configuration
    kafka_brokers = cluster_nodes.map do |n|
      node_hostname = n['hostname']
      node_domain = n['domain'] || domain
      "#{node_hostname}.#{node_domain}:9092"
    end
    
    node.run_state['kafka_brokers'] = kafka_brokers
    Chef::Log.info("Kafka brokers: #{kafka_brokers.join(', ')}")
    
    # Extract IP addresses for SAN certificates
    kafka_ips = cluster_nodes.map { |n| n['ipaddress'] }.compact.sort
    node.run_state['kafka_ips'] = kafka_ips
    Chef::Log.info("Kafka cluster IP addresses: #{kafka_ips.join(', ')}")
    
    # Build controller quorum voters for KRaft mode (node_id@hostname:port)
    controller_voters = cluster_nodes.map do |n|
      # Extract node_id from hostname (e.g., "kafka-node-1" -> "1")
      node_hostname = n['hostname']
      extracted_node_id = node_hostname.match(/(\d+)$/)[1]
      node_domain = n['domain'] || domain
      "#{extracted_node_id}@#{node_hostname}.#{node_domain}:9093"
    end.join(',')
    node.run_state['controller_voters'] = controller_voters
    Chef::Log.info("Kafka controller voters: #{controller_voters}")
    
    # Build bootstrap servers list
    bootstrap_servers = cluster_nodes.map do |n|
      node_hostname = n['hostname']
      node_domain = n['domain'] || domain
      "#{node_hostname}.#{node_domain}:9092"
    end.join(',')
    node.run_state['bootstrap_servers'] = bootstrap_servers
    Chef::Log.info("Kafka bootstrap servers: #{bootstrap_servers}")
  end
  action :run
end
# Certificate setup
if use_pki_cert
  # Use Vault PKI for certificates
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

  vault_certificates "#{hostname}.#{domain}" do
    certificate_type 'subdomain'
    pki_server_uri lazy { node.run_state['vault_pki_url'] } 
    access_token lazy { node.run_state['vault_pki_token'] }
    fqdn "#{hostname}.#{domain}"
    alt_names ["#{hostname}.#{domain}"]
    output_dir "#{node['kafka']['dir']}/ssl"
    cert_filename 'kafka.crt'
    key_filename 'kafka.key'
    ca_filename 'kafka-ca.crt'
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    action :create
  end

  # Create fullchain certificate for Kafka
  file "#{node['kafka']['dir']}/ssl/kafka.fullchain.crt" do
    content lazy {
      cert = ::File.read("#{node['kafka']['dir']}/ssl/kafka.crt")
      ca = ::File.read("#{node['kafka']['dir']}/ssl/kafka-ca.crt")
      cert.strip + "\n" + ca.strip + "\n"
    }
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    action :create
  end
else
  # Use ssl_certs resource for self-signed certificates
  ssl_certs 'kafka_cluster_ca' do
    ca_name 'Kafka Cluster Root CA'
    output_dir "#{node['kafka']['dir']}/ssl"
    cluster true
    node_id node_id
    unique_id unique_id
    role_name 'kafka_node'
    key_size 4096
    validity_days 3650
    organization 'Kafka Cluster'
    ca_cert_filename 'kafka-ca.crt'
    ca_key_filename 'kafka-ca.key'
    owner node['kafka']['user']
    group node['kafka']['group']
    action :create_ca
  end

  # Generate Kafka server certificate with SANs
  ssl_certs 'kafka_server_cert' do
    output_dir "#{node['kafka']['dir']}/ssl"
    common_name "#{hostname}.#{domain}"
    san_dns lazy {
      cluster_nodes = node.run_state['kafka_cluster_nodes']
      dns_names = cluster_nodes.map { |n| "#{n['hostname']}.#{domain}" }
      dns_names << "#{hostname}.#{domain}"
      dns_names.uniq
    }
    san_ip lazy { node.run_state['kafka_ips'] }
    cert_name 'kafka'
    cert_validity_days 3650
    owner node['kafka']['user']
    group node['kafka']['group']
    action :generate_cert
  end

  # Create fullchain certificate
  file "#{node['kafka']['dir']}/ssl/kafka.fullchain.crt" do
    content lazy {
      cert = ::File.read("#{node['kafka']['dir']}/ssl/kafka.crt")
      ca = ::File.read("#{node['kafka']['dir']}/ssl/kafka-ca.crt")
      cert.strip + "\n" + ca.strip + "\n"
    }
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    action :create
  end
end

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

# Use deterministic cluster UUID for all nodes
file "#{node['kafka']['dir']}/kafka_cluster_id.txt" do
  content kafka_uuid
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0600'
  action :create
  not_if { ::File.exist?("#{node['kafka']['dir']}/kafka_cluster_id.txt") }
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
    kafka_node: "#{hostname}.#{domain}",
    kafka_node_id: node_id,
    controller_voters: lazy { node.run_state['controller_voters'] },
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
      bootstrap_servers: lazy { node.run_state['bootstrap_servers'] },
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

ruby_block 'build service_secret' do
  block do
    require 'base64'
    require 'json'
    require 'mixlib/shellout'

    cluster_nodes = node.run_state['kafka_cluster_nodes']
    kafka_nodes = cluster_nodes.select { |n| n['hostname'] =~ /\d+$/ }
    kafka_nodes_fqdns = kafka_nodes.map { |n| n['fqdn'] }

    secrets = {
      'address'       => kafka_nodes_fqdns.sort[0],
      'address2'      => kafka_nodes_fqdns.sort[1],
      'address3'      => kafka_nodes_fqdns.sort[2],
      'address_port'  => "#{kafka_nodes_fqdns.sort[0]}:9092",
      'port'          => "9092",
      'user.password'      => node['metadata']['kafka_node']['keystore_password']
    }

    ca_crt          = ::File.read("#{node['kafka']['dir']}/ssl/kafka-ca.crt")
    user_crt        = ::File.read("#{node['kafka']['dir']}/ssl/kafka.fullchain.crt")
    key_path        = "#{node['kafka']['dir']}/ssl/kafka.key"
    keystore_jks    = ::File.read("#{node['kafka']['dir']}/ssl/kafka.keystore.jks")
    truststore_jks  = ::File.read("#{node['kafka']['dir']}/ssl/kafka.truststore.jks")

    # Convert key to unencrypted PKCS#8 for apps that don't accept PKCS#1.
    pkcs8_cmd = Mixlib::ShellOut.new("openssl pkcs8 -topk8 -nocrypt -in #{key_path}")
    pkcs8_cmd.run_command
    pkcs8_cmd.error!
    user_key_pkcs8 = pkcs8_cmd.stdout

    secrets['ca.crt']         = Base64.strict_encode64(ca_crt)
    secrets['user.crt']       = Base64.strict_encode64(user_crt)
    secrets['user.key']       = Base64.strict_encode64(user_key_pkcs8)
    secrets['keystore.jks']   = Base64.strict_encode64(keystore_jks)
    secrets['truststore.jks'] = Base64.strict_encode64(truststore_jks)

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
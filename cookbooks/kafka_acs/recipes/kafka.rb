#
# Cookbook:: kafka-install
# Recipe:: kafka
#
# Copyright:: 2023, The Authors, All Rights Reserved.

user node['kafka']['user'] do
    comment node['kafka']['usercomm']
    shell '/sbin/nologin'
end

group node['kafka']['group'] do
    action :create
    members node['kafka']['user']
    append true
end

group 'sudo' do
    action :modify
    members node['kafka']['user']
    append true
end

directory node['kafka']['dir'] do
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0755'
    action :create
    recursive true
end

# packet_link = node['kafka']['source']
# http_code = `curl -s -o /dev/null -w "%{http_code}" #{packet_link}`
# node.default['http_code'] = http_code

# log "Source URL returned code: #{http_code}" do
#   level :info
# end

# log 'Standard installation...' do
#   level :info
#   only_if { http_code.include?('200') }
# end
remote_file '/tmp/kafka.tgz' do
  source node['kafka']['source']
  mode '0644'
  action :create
  # only_if { http_code.include?('200') }
end

# log 'Storage installation...' do
#   level :info
#   not_if { http_code.include?('200') }
# end
# remote_file '/tmp/kafka.tgz' do
#   source node['metadata']['common']['storage_url'] + node['kafka']['bin_path']
#   mode '0644'
#   action :create
#   not_if { http_code.include?('200') }
# end

bash 'unpack_kafka' do
    user node['kafka']['user']
    group node['kafka']['group']
    cwd '/tmp'
    code "tar -xvzf kafka.tgz -C #{node['kafka']['dir']} --strip 1"
end

if node['metadata']['kafka']['add_data_volume'] == 'true'
  mount_path node['kafka']['dir'] do
    device node['kafka']['data_device_path']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['kafka']['user']
    group node['kafka']['group']
    action :mount
  end
else
  directory node['kafka']['dir'] do
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0700'
    action :create
    recursive true
  end
end

# Add kafka hostname to /etc/hosts
hostname = node['metadata']['kafka']['hostname']
domain = node['metadata']['kafka']['domain']
kafka_hostname = "#{hostname}.#{domain}"

execute 'add kafka hostname to /etc/hosts' do
  command "echo '#{node['ipaddress']} #{kafka_hostname}' >> /etc/hosts"
  not_if "grep -q '#{kafka_hostname}' /etc/hosts"
end

# --- Refactored SSL Certificate and Keystore/Truststore Creation ---
certs_dir = node['kafka']['certs_dir']
keystore_password = node['metadata']['kafka']['keystore_password']
hostname = node['metadata']['kafka']['hostname']
domain = node['metadata']['kafka']['domain']
use_pki_cert = node['metadata']['kafka']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['kafka']['vault_service_name']

directory certs_dir do
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0700'
  action :create
  recursive true
end

log "Kafka SSL configuration: use_pki_cert=#{use_pki_cert}, hostname=#{hostname}, domain=#{domain}"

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
    output_dir certs_dir
    cert_filename 'kafka.crt'
    key_filename 'kafka.key'
    ca_filename 'kafka-ca.crt'
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    action :create
  end

  # Create fullchain certificate (cert + ca, but NOT key)
  file "#{certs_dir}/kafka.fullchain.crt" do
    content lazy {
      cert = ::File.read("#{certs_dir}/kafka.crt")
      ca = ::File.read("#{certs_dir}/kafka-ca.crt")
      cert.strip + "\n" + ca.strip + "\n"
    }
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    action :create
  end

  # Generate PKCS12 keystore from Vault certificates
  bash 'generate_pkcs12_keystore_vault' do
    user node['kafka']['user']
    group node['kafka']['group']
    cwd certs_dir
    code <<-BASH
      set -e
      openssl pkcs12 -export \
        -in kafka.fullchain.crt \
        -inkey kafka.key \
        -name kafka \
        -out kafka.p12 \
        -passout pass:#{keystore_password}
    BASH
    not_if { ::File.exist?("#{certs_dir}/kafka.p12") }
  end

  # Import PKCS12 into JKS keystore
  bash 'import_pkcs12_to_jks_keystore_vault' do
    user node['kafka']['user']
    group node['kafka']['group']
    cwd certs_dir
    code <<-BASH
      set -e
      keytool -importkeystore \
        -deststorepass #{keystore_password} \
        -destkeypass #{keystore_password} \
        -destkeystore kafka.keystore.jks \
        -srckeystore kafka.p12 \
        -srcstoretype PKCS12 \
        -srcstorepass #{keystore_password} \
        -alias kafka
    BASH
    not_if { ::File.exist?("#{certs_dir}/kafka.keystore.jks") }
  end

  # Create JKS truststore with CA certificate
  bash 'create_jks_truststore_vault' do
    user node['kafka']['user']
    group node['kafka']['group']
    cwd certs_dir
    code <<-BASH
      set -e
      keytool -import -trustcacerts -alias CARoot \
        -file kafka-ca.crt \
        -keystore kafka.truststore.jks \
        -storepass #{keystore_password} \
        -noprompt
    BASH
    not_if { ::File.exist?("#{certs_dir}/kafka.truststore.jks") }
  end
else
  # Use ssl_certs resource for self-signed certificates
  ssl_certs 'kafka_ca' do
    ca_name 'Kafka Root CA'
    output_dir certs_dir
    cluster false
    key_size 4096
    validity_days 3650
    organization 'Kafka Service'
    ca_cert_filename 'kafka-ca.crt'
    ca_key_filename 'kafka-ca.key'
    owner node['kafka']['user']
    group node['kafka']['group']
    action :create_ca
  end

  # Generate Kafka server certificate
  ssl_certs 'kafka_server_cert' do
    output_dir certs_dir
    common_name "#{hostname}.#{domain}"
    san_dns ["#{hostname}.#{domain}", node['fqdn']]
    san_ip [node['ipaddress']]
    cert_name 'kafka'
    cert_validity_days 3650
    owner node['kafka']['user']
    group node['kafka']['group']
    action :generate_cert
  end

  # Create fullchain certificate (cert + ca, but NOT key)
  file "#{certs_dir}/kafka.fullchain.crt" do
    content lazy {
      cert = ::File.read("#{certs_dir}/kafka.crt")
      ca = ::File.read("#{certs_dir}/kafka-ca.crt")
      cert.strip + "\n" + ca.strip + "\n"
    }
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0600'
    action :create
  end

  # Generate PKCS12 keystore from self-signed certificates
  bash 'generate_pkcs12_keystore_self_signed' do
    user node['kafka']['user']
    group node['kafka']['group']
    cwd certs_dir
    code <<-BASH
      set -e
      openssl pkcs12 -export \
        -in kafka.fullchain.crt \
        -inkey kafka.key \
        -name kafka \
        -out kafka.p12 \
        -passout pass:#{keystore_password}
    BASH
    not_if { ::File.exist?("#{certs_dir}/kafka.p12") }
  end

  # Import PKCS12 into JKS keystore
  bash 'import_pkcs12_to_jks_keystore_self_signed' do
    user node['kafka']['user']
    group node['kafka']['group']
    cwd certs_dir
    code <<-BASH
      set -e
      keytool -importkeystore \
        -deststorepass #{keystore_password} \
        -destkeypass #{keystore_password} \
        -destkeystore kafka.keystore.jks \
        -srckeystore kafka.p12 \
        -srcstoretype PKCS12 \
        -srcstorepass #{keystore_password} \
        -alias kafka
    BASH
    not_if { ::File.exist?("#{certs_dir}/kafka.keystore.jks") }
  end

  # Create JKS truststore with CA certificate
  bash 'create_jks_truststore_self_signed' do
    user node['kafka']['user']
    group node['kafka']['group']
    cwd certs_dir
    code <<-BASH
      set -e
      keytool -import -trustcacerts -alias CARoot \
        -file kafka-ca.crt \
        -keystore kafka.truststore.jks \
        -storepass #{keystore_password} \
        -noprompt
    BASH
    not_if { ::File.exist?("#{certs_dir}/kafka.truststore.jks") }
  end
end

# Generate cluster ID for KRaft mode
bash 'generate_cluster_id' do
  user node['kafka']['user']
  group node['kafka']['group']
  cwd node['kafka']['dir']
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
  only_if { !::File.exist?("#{node['kafka']['dir']}/kafka_cluster_id.txt") || ::File.zero?("#{node['kafka']['dir']}/kafka_cluster_id.txt") }
end

template node['kafka']['dir'] + '/config/server.properties' do   
  source 'server.properties.erb'
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0644'
  action :create
  variables(
    enable_ssl: node['metadata']['kafka']['configure_ssl'] == 'true',
    kafka_ssldir: node['kafka']['certs_dir'],
    kafka_port: node['metadata']['kafka']['port'],
    kafka_logdir: node['kafka']['logdir'],
    kafka_pw: keystore_password,
    kafka_node_id: node['metadata']['kafka']['node_id'] || '1',
    kafka_hostname: kafka_hostname
  )
  notifies :restart, 'systemd_unit[kafka.service]'
end

# Format storage for KRaft metadata
bash 'format_kraft_storage' do
  user node['kafka']['user']
  group node['kafka']['group']
  cwd node['kafka']['dir']
  code lazy { 
    cluster_id = ::File.read("#{node['kafka']['dir']}/kafka_cluster_id.txt").strip
    "./bin/kafka-storage.sh format -t #{cluster_id} -c ./config/server.properties"
  }
  live_stream true
  only_if { ::File.exist?("#{node['kafka']['dir']}/kafka_cluster_id.txt") && !::File.exist?("#{node['kafka']['logdir']}/meta.properties") }
end

# Create client.properties for easy client connections
template "#{certs_dir}/client.properties" do   
  source 'client.properties.erb'
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0600'
  sensitive true
  action :create
  variables(
    enable_ssl: node['metadata']['kafka']['configure_ssl'] == 'true',
    kafka_ssldir: node['kafka']['certs_dir'],
    kafka_port: node['metadata']['kafka']['port'],
    kafka_hostname: kafka_hostname,
    kafka_pw: keystore_password
  )
end

# Open firewall ports for KRaft mode
if node['platform_family'] == 'rhel'
  execute 'open_kafka_ports_in_firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=#{node['metadata']['kafka']['port']}/tcp
    firewall-cmd --permanent --add-port=9093/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end

template "#{node['kafka']['dir']}/bin/kafka-server-start.sh" do
  source 'kafka-server-start.sh.erb'
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0755'
  only_if { node['metadata']['kafka']['enable_monitoring'] == 'true' }
end

systemd_unit 'kafka.service' do
    content({ Unit: {
              Description: 'Apache Kafka (KRaft mode)',
              Requires: 'network.target remote-fs.target',
              After: 'network.target remote-fs.target',
            },
            Service: {
              Type: 'simple',
              User: node['kafka']['user'],
              ExecStart: "/bin/sh -c \'#{node['kafka']['dir']}/bin/kafka-server-start.sh #{node['kafka']['dir']}/config/server.properties > #{node['kafka']['logdir']}/kafka.log 2>&1\'",
              ExecStop: "#{node['kafka']['dir']}/bin/kafka-server-stop.sh",
              Restart: 'always',
              RestartSec: '10',
            },
            Install: {
              WantedBy: 'multi-user.target',
            } })
    action [:create, :enable, :start]
end

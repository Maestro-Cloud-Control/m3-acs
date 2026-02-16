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
  mount_path node['kafka']['logdir'] do
    device node['kafka']['data_device_path']
    fstype 'ext4'
    mount_options 'defaults'
    owner node['kafka']['user']
    group node['kafka']['group']
    action :mount
  end
else
  directory node['kafka']['logdir'] do
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0700'
    action :create
    recursive true
  end
end

# Add kafka hostname to /etc/hosts
domain = node['metadata']['kafka']['domain']
kafka_hostname = "kafka.#{domain}"

file '/etc/hosts' do
  content lazy {
    current_content = ::File.exist?('/etc/hosts') ? ::File.read('/etc/hosts') : ''
    unless current_content.include?(domain)
      current_content + "\n#{node['ipaddress']} #{kafka_hostname}\n"
    else
      current_content
    end
  }
  mode '0644'
  action :create
  not_if { ::File.exist?('/etc/hosts') && ::File.read('/etc/hosts').include?(domain) }
end

# --- Refactored SSL Certificate and Keystore/Truststore Creation ---
certs_dir = node['kafka']['certs_dir']
keystore_password = node['metadata']['kafka']['keystore_password']

directory certs_dir do
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0700'
  action :create
  recursive true
end

log 'Generating certificates...'

# Generate CA key and cert (if not exist)
bash 'Generate CA cert and key' do
  user node['kafka']['user']
  group node['kafka']['group']
  cwd certs_dir
  live_stream true
  # sensitive true
  code <<-EOH
    set -e
    openssl req -new -x509 -nodes \
      -keyout kafka-ca.key \
      -out kafka-ca.crt \
      -days 36500 \
      -subj "/CN=KafkaClusterCA"
  EOH
  only_if { !::File.exist?("#{certs_dir}/kafka-ca.crt") }
end

# Generate san.cnf
template "#{certs_dir}/openssl-san-kafka.cnf" do
  source 'kafka-san.cnf.erb'
  owner node['kafka']['user']
  group node['kafka']['group']
  mode '0600'
  sensitive true
  variables(
    domain: domain,
    san_dns: ["kafka.#{domain}", node['fqdn']]
  )
  action :create
  only_if { !::File.exist?("#{certs_dir}/openssl-san-kafka.cnf") }
end

# Generate certs for Kafka nodes
bash 'Generate kafka cert and key' do
  user node['kafka']['user']
  group node['kafka']['group']
  cwd certs_dir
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
  only_if { !::File.exist?("#{certs_dir}/kafka.fullchain.crt") }
end

# Generate keystore and truststore for Kafka
bash "Generate PCKS12 keystore" do
  user node['kafka']['user']
  group node['kafka']['group']
  cwd certs_dir
  live_stream true
  # sensitive true
  code <<-EOH
    set -e
    openssl pkcs12 -export \
      -in kafka.fullchain.crt \
      -inkey kafka.key \
      -chain -CAfile kafka-ca.crt \
      -name kafka \
      -out kafka.p12 \
      -passout pass:#{keystore_password}
  EOH
  only_if { !::File.exist?("#{certs_dir}/kafka.p12") }
end

# Import PKCS12 into JKS keystore
bash "Import PKCS12 into JKS" do
  user node['kafka']['user']
  group node['kafka']['group']
  cwd certs_dir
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
  only_if { !::File.exist?("#{certs_dir}/kafka.keystore.jks") }
end

# Create truststore with CA if not exists
bash "Import PKCS12 into JKS" do
  user node['kafka']['user']
  group node['kafka']['group']
  cwd certs_dir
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
  only_if { !::File.exist?("#{certs_dir}/kafka.truststore.jks") }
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

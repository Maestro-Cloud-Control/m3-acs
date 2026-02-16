provides :kafka_certs
unified_mode true

property :certs_dir, String, name_property: true
property :ca_common_name, String, default: 'Kafka Root CA'
property :server_common_name, String, default: lazy { node['fqdn'] }
property :client_common_name, String, default: 'Kafka Client'
property :key_size, Integer, default: 2048
property :ca_validity_days, Integer, default: 3650
property :cert_validity_days, Integer, default: 365
property :owner, String, default: 'kafka'
property :group, String, default: 'kafka'
property :domain, String, default: 'kafka.service.example.com'
property :san_dns, Array, default: lazy { [node['fqdn']] } # List of DNS names for SAN

action :create do
  # Ensure certificates directory exists
  directory new_resource.certs_dir do
    owner 'root'
    group 'root'
    mode '0755'
    recursive true
  end

  # Generate Root CA private key and certificate
  execute 'generate_kafka_root_ca_key' do
    command <<-EOH
      openssl req -new -x509 -nodes \
        -keyout #{new_resource.certs_dir}/kafka-ca.key \
        -out #{new_resource.certs_dir}/kafka-ca.crt \
        -days #{new_resource.ca_validity_days} \
        -subj "/CN=#{new_resource.ca_common_name}"
    EOH
    creates "#{new_resource.certs_dir}/kafka-ca.key"
    notifies :run, 'execute[set_kafka_root_ca_key_permissions]', :immediately
  end

  execute 'set_kafka_root_ca_key_permissions' do
    command "chmod 600 #{new_resource.certs_dir}/kafka-ca*"
    action :nothing
  end

  # Generate Server private key
  execute 'generate_kafka_server_key' do
    command "openssl genrsa -out #{new_resource.certs_dir}/kafka-server.key #{new_resource.key_size}"
    creates "#{new_resource.certs_dir}/kafka-server.key"
    notifies :run, 'execute[set_kafka_server_key_permissions]', :immediately
  end

  execute 'set_kafka_server_key_permissions' do
    command "chmod 600 #{new_resource.certs_dir}/kafka-server.key && chown #{new_resource.owner}:#{new_resource.group} #{new_resource.certs_dir}/kafka-server.key"
    action :nothing
  end

  # Generate SAN configuration file
  template "#{new_resource.certs_dir}/kafka-san.cnf" do
    source 'kafka-san.cnf.erb'
    owner new_resource.owner
    group new_resource.group
    mode '0644'
    variables(
      domain: new_resource.domain,
      san_dns: new_resource.san_dns,
      common_name: new_resource.server_common_name
    )
    action :create
  end

  # Generate Server certificate signing request with SAN
  execute 'generate_kafka_server_csr' do
    command <<-EOH
      openssl req -new \
        -key #{new_resource.certs_dir}/kafka-server.key \
        -out #{new_resource.certs_dir}/kafka-server.csr \
        -config #{new_resource.certs_dir}/kafka-san.cnf
    EOH
    creates "#{new_resource.certs_dir}/kafka-server.csr"
  end

  # Generate Server certificate signed by Root CA with SAN
  execute 'generate_kafka_server_cert' do
    command <<-EOH
      openssl x509 -req -days #{new_resource.cert_validity_days} \
        -in #{new_resource.certs_dir}/kafka-server.csr \
        -CA #{new_resource.certs_dir}/kafka-ca.crt \
        -CAkey #{new_resource.certs_dir}/kafka-ca.key \
        -CAcreateserial \
        -out #{new_resource.certs_dir}/kafka-server.crt \
        -extensions v3_req -extfile #{new_resource.certs_dir}/kafka-san.cnf
    EOH
    creates "#{new_resource.certs_dir}/kafka-server.crt"
  end

  # Generate Client private key
  execute 'generate_kafka_client_key' do
    command "openssl genrsa -out #{new_resource.certs_dir}/kafka-client.key #{new_resource.key_size}"
    creates "#{new_resource.certs_dir}/kafka-client.key"
    notifies :run, 'execute[set_kafka_client_key_permissions]', :immediately
  end

  execute 'set_kafka_client_key_permissions' do
    command "chmod 600 #{new_resource.certs_dir}/kafka-client.key && chown #{new_resource.owner}:#{new_resource.group} #{new_resource.certs_dir}/kafka-client.key"
    action :nothing
  end

  # Generate Client certificate signing request
  execute 'generate_kafka_client_csr' do
    command <<-EOH
      openssl req -new \
        -key #{new_resource.certs_dir}/kafka-client.key \
        -out #{new_resource.certs_dir}/kafka-client.csr \
        -subj "/CN=#{new_resource.client_common_name}"
    EOH
    creates "#{new_resource.certs_dir}/kafka-client.csr"
  end

  # Generate Client certificate signed by Root CA
  execute 'generate_kafka_client_cert' do
    command <<-EOH
      openssl x509 -req -days #{new_resource.cert_validity_days} \
        -in #{new_resource.certs_dir}/kafka-client.csr \
        -CA #{new_resource.certs_dir}/kafka-ca.crt \
        -CAkey #{new_resource.certs_dir}/kafka-ca.key \
        -CAcreateserial \
        -out #{new_resource.certs_dir}/kafka-client.crt
    EOH
    creates "#{new_resource.certs_dir}/kafka-client.crt"
  end

  # Generate Keystore and Truststore for Kafka (Java-based)
  # Create server keystore
  execute 'create_kafka_server_keystore' do
    command <<-EOH
      openssl pkcs12 -export -in #{new_resource.certs_dir}/kafka-server.crt \
        -inkey #{new_resource.certs_dir}/kafka-server.key \
        -out #{new_resource.certs_dir}/kafka-server.p12 \
        -name kafka-server -CAfile #{new_resource.certs_dir}/kafka-ca.crt \
        -caname kafka-ca -password pass:kafka123
    EOH
    creates "#{new_resource.certs_dir}/kafka-server.p12"
  end

  execute 'import_kafka_server_keystore' do
    command <<-EOH
      keytool -importkeystore -deststorepass kafka123 -destkeypass kafka123 \
        -destkeystore #{new_resource.certs_dir}/kafka-server.keystore.jks \
        -srckeystore #{new_resource.certs_dir}/kafka-server.p12 \
        -srcstoretype PKCS12 -srcstorepass kafka123 -alias kafka-server
    EOH
    creates "#{new_resource.certs_dir}/kafka-server.keystore.jks"
  end

  # Create truststore
  execute 'create_kafka_truststore' do
    command <<-EOH
      keytool -keystore #{new_resource.certs_dir}/kafka-server.truststore.jks \
        -alias kafka-ca -import -file #{new_resource.certs_dir}/kafka-ca.crt \
        -storepass kafka123 -keypass kafka123 -noprompt
    EOH
    creates "#{new_resource.certs_dir}/kafka-server.truststore.jks"
  end

  # Clean up CSR files
  file "#{new_resource.certs_dir}/kafka-server.csr" do
    action :delete
    only_if { ::File.exist?("#{new_resource.certs_dir}/kafka-server.crt") }
  end

  file "#{new_resource.certs_dir}/kafka-client.csr" do
    action :delete
    only_if { ::File.exist?("#{new_resource.certs_dir}/kafka-client.crt") }
  end

  # Set appropriate permissions on certificate files
  %w[kafka-ca.crt kafka-server.crt kafka-client.crt].each do |cert_file|
    file "#{new_resource.certs_dir}/#{cert_file}" do
      owner new_resource.owner
      group new_resource.group
      mode '0644'
    end
  end

  # Set appropriate permissions on keystore and truststore files
  %w[kafka-server.keystore.jks kafka-server.truststore.jks].each do |store_file|
    file "#{new_resource.certs_dir}/#{store_file}" do
      owner new_resource.owner
      group new_resource.group
      mode '0644'
    end
  end
end

action :delete do
  %w[kafka-ca.key kafka-ca.crt kafka-server.key kafka-server.crt kafka-client.key kafka-client.crt kafka-server.keystore.jks kafka-server.truststore.jks kafka-server.p12].each do |cert_file|
    file "#{new_resource.certs_dir}/#{cert_file}" do
      action :delete
    end
  end
end
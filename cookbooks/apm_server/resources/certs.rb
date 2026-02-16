# Custom resource for generating SSL certificates
# Based on vault cookbook pattern
provides :apm_server_certs
unified_mode true

property :certs_dir, String, name_property: true
property :ca_common_name, String, default: 'APM Server Root CA'
property :server_common_name, String, default: 'APM Server'
property :client_common_name, String, default: 'APM Client'
property :key_size, Integer, default: 2048
property :ca_validity_days, Integer, default: 3650
property :cert_validity_days, Integer, default: 365
property :owner, String, default: 'apm-server'
property :group, String, default: 'apm-server'
property :domain, String, required: true

action :create do
  # Ensure certificates directory exists
  directory new_resource.certs_dir do
    owner new_resource.owner
    group new_resource.group
    mode '0755'
    recursive true
  end

  # Generate Root CA private key and certificate
  execute 'generate_root_ca_key' do
    command <<-EOH
      openssl req -new -x509 -nodes \
        -keyout #{new_resource.certs_dir}/rootCA.key \
        -out #{new_resource.certs_dir}/rootCA.crt \
        -days #{new_resource.ca_validity_days} \
        -subj "/CN=#{new_resource.ca_common_name}"
    EOH
    creates "#{new_resource.certs_dir}/rootCA.key"
    notifies :run, 'execute[set_root_ca_key_permissions]', :immediately
  end

  execute 'set_root_ca_key_permissions' do
    command "chmod 600 #{new_resource.certs_dir}/rootCA*"
    action :nothing
  end

  # Generate Server private key
  execute 'generate_server_key' do
    command "openssl genrsa -out #{new_resource.certs_dir}/server.key #{new_resource.key_size}"
    creates "#{new_resource.certs_dir}/server.key"
    notifies :run, 'execute[set_server_key_permissions]', :immediately
  end

  execute 'set_server_key_permissions' do
    command "chmod 600 #{new_resource.certs_dir}/server.key && chown #{new_resource.owner}:#{new_resource.group} #{new_resource.certs_dir}/server.key"
    action :nothing
  end

  # Build SAN DNS list
  san_dns_list = [
    "apms.#{new_resource.domain}",
    "apms.internal.#{new_resource.domain}",
    node['fqdn'],
    node['hostname'],
    'localhost'
  ]

  # Generate SAN configuration file
  template "#{new_resource.certs_dir}/san.cnf" do
    source 'san.cnf.erb'
    cookbook 'apm_server'
    owner new_resource.owner
    group new_resource.group
    mode '0644'
    variables(
      domain: new_resource.domain,
      san_dns: san_dns_list,
      common_name: new_resource.server_common_name
    )
    action :create
  end

  # Generate Server certificate signing request with SAN
  execute 'generate_server_csr' do
    command <<-EOH
      openssl req -new \
        -key #{new_resource.certs_dir}/server.key \
        -out #{new_resource.certs_dir}/server.csr \
        -config #{new_resource.certs_dir}/san.cnf
    EOH
    creates "#{new_resource.certs_dir}/server.csr"
  end

  # Generate Server certificate signed by Root CA with SAN
  execute 'generate_server_cert' do
    command <<-EOH
      openssl x509 -req -days #{new_resource.cert_validity_days} \
        -in #{new_resource.certs_dir}/server.csr \
        -CA #{new_resource.certs_dir}/rootCA.crt \
        -CAkey #{new_resource.certs_dir}/rootCA.key \
        -CAcreateserial \
        -out #{new_resource.certs_dir}/server.crt \
        -extensions v3_req -extfile #{new_resource.certs_dir}/san.cnf
    EOH
    creates "#{new_resource.certs_dir}/server.crt"
  end

  # Generate Client private key
  execute 'generate_client_key' do
    command "openssl genrsa -out #{new_resource.certs_dir}/client.key #{new_resource.key_size}"
    creates "#{new_resource.certs_dir}/client.key"
    notifies :run, 'execute[set_client_key_permissions]', :immediately
  end

  execute 'set_client_key_permissions' do
    command "chmod 600 #{new_resource.certs_dir}/client.key && chown #{new_resource.owner}:#{new_resource.group} #{new_resource.certs_dir}/client.key"
    action :nothing
  end

  # Generate Client certificate signing request
  execute 'generate_client_csr' do
    command <<-EOH
      openssl req -new \
        -key #{new_resource.certs_dir}/client.key \
        -out #{new_resource.certs_dir}/client.csr \
        -subj "/CN=#{new_resource.client_common_name}"
    EOH
    creates "#{new_resource.certs_dir}/client.csr"
  end

  # Generate Client certificate signed by Root CA
  execute 'generate_client_cert' do
    command <<-EOH
      openssl x509 -req -days #{new_resource.cert_validity_days} \
        -in #{new_resource.certs_dir}/client.csr \
        -CA #{new_resource.certs_dir}/rootCA.crt \
        -CAkey #{new_resource.certs_dir}/rootCA.key \
        -CAcreateserial \
        -out #{new_resource.certs_dir}/client.crt
    EOH
    creates "#{new_resource.certs_dir}/client.crt"
  end

  # Clean up CSR files
  file "#{new_resource.certs_dir}/server.csr" do
    action :delete
    only_if { ::File.exist?("#{new_resource.certs_dir}/server.crt") }
  end

  file "#{new_resource.certs_dir}/client.csr" do
    action :delete
    only_if { ::File.exist?("#{new_resource.certs_dir}/client.crt") }
  end

  # Set appropriate permissions on certificate files
  %w[rootCA.crt server.crt client.crt].each do |cert_file|
    file "#{new_resource.certs_dir}/#{cert_file}" do
      owner new_resource.owner
      group new_resource.group
      mode '0644'
    end
  end
end


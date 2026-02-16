provides :postgresql_cluster_certs
unified_mode true 
property :certs_dir, String, name_property: true
property :ca_common_name, String, default: 'PostgreSQL Cluster Root CA'
property :server_common_name, String, default: lazy { node['fqdn'] }
property :client_common_name, String, default: 'PostgreSQL Cluster Client Certificate'
property :key_size, Integer, default: 2048
property :ca_validity_days, Integer, default: 3650
property :cert_validity_days, Integer, default: 365
property :owner, String, default: 'postgres'
property :group, String, default: 'postgres'
property :domain, String, default: 'service.example.com'
property :san_dns, Array, default: lazy { [node['fqdn']] } # List of DNS names for SAN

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

  # Generate SAN configuration file
  template "#{new_resource.certs_dir}/san.cnf" do
    source 'san.cnf.erb'
    owner new_resource.owner
    group new_resource.group
    mode '0644'
    variables(
      domain: new_resource.domain,
      san_dns: new_resource.san_dns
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

action :delete do
  %w[rootCA.key rootCA.crt server.key server.crt client.key client.crt].each do |cert_file|
    file "#{new_resource.certs_dir}/#{cert_file}" do
      action :delete
    end
  end
end

action :organize do
  # Create subdirectories
  %w[CAs client].each do |subdir|
    directory "#{new_resource.certs_dir}/#{subdir}" do
      owner new_resource.owner
      group new_resource.group
      mode '0755'
      recursive true
    end
  end

  # Move and rename CA files to CAs folder
  file "#{new_resource.certs_dir}/CAs/private.key" do
    content lazy { ::File.read("#{new_resource.certs_dir}/rootCA.key") }
    owner new_resource.owner
    group new_resource.group
    mode '0600'
    only_if { ::File.exist?("#{new_resource.certs_dir}/rootCA.key") }
  end

  file "#{new_resource.certs_dir}/CAs/public.crt" do
    content lazy { ::File.read("#{new_resource.certs_dir}/rootCA.crt") }
    owner new_resource.owner
    group new_resource.group
    mode '0644'
    only_if { ::File.exist?("#{new_resource.certs_dir}/rootCA.crt") }
  end

  # Rename server files in main directory
  file "#{new_resource.certs_dir}/private.key" do
    content lazy { ::File.read("#{new_resource.certs_dir}/server.key") }
    owner new_resource.owner
    group new_resource.group
    mode '0600'
    only_if { ::File.exist?("#{new_resource.certs_dir}/server.key") }
  end

  file "#{new_resource.certs_dir}/public.crt" do
    content lazy { ::File.read("#{new_resource.certs_dir}/server.crt") }
    owner new_resource.owner
    group new_resource.group
    mode '0644'
    only_if { ::File.exist?("#{new_resource.certs_dir}/server.crt") }
  end

  # Move client files to client folder (no renaming)
  file "#{new_resource.certs_dir}/client/private.key" do
    content lazy { ::File.read("#{new_resource.certs_dir}/client.key") }
    owner new_resource.owner
    group new_resource.group
    mode '0600'
    only_if { ::File.exist?("#{new_resource.certs_dir}/client.key") }
  end

  file "#{new_resource.certs_dir}/client/public.crt" do
    content lazy { ::File.read("#{new_resource.certs_dir}/client.crt") }
    owner new_resource.owner
    group new_resource.group
    mode '0644'
    only_if { ::File.exist?("#{new_resource.certs_dir}/client.crt") }
  end

  # Remove original files after moving
  %w[rootCA.key rootCA.crt server.key server.crt client.key client.crt].each do |cert_file|
    file "#{new_resource.certs_dir}/#{cert_file}" do
      action :delete
      only_if { ::File.exist?("#{new_resource.certs_dir}/#{cert_file}") }
    end
  end
end

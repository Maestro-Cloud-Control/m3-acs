provides :mongo_certs # creates  custom resource
unified_mode true # everything inside the resource happens in converge time and not in compile (helps not to brak logic)
property :certs_dir, String, name_property: true
property :ca_common_name, String, default: 'Service Root CA'
property :server_common_name, String, default: lazy { node['fqdn'] }
property :client_common_name, String, default: 'Service Client Certificate'
property :key_size, Integer, default: 2048
property :ca_validity_days, Integer, default: 3650
property :cert_validity_days, Integer, default: 3650
property :owner, String, default: 'root'
property :group, String, default: 'root'
property :domain, String, default: 'service.example.com'
property :san_dns, Array, default: lazy { [node['fqdn']] } #  lazy - generate in run time // creatList of DNS names for SAN

action :create do
  # Ensure certificates directory exists
  directory new_resource.certs_dir do
    owner new_resource.owner
    group new_resource.group
    mode '0755'
    recursive true
  end

  # Create subdirectories
  %w(server client CAs).each do |subdir|
    directory "#{new_resource.certs_dir}/#{subdir}" do
      owner new_resource.owner
      group new_resource.group
      mode '0755'
      recursive true
    end
  end

  # Generate Root CA private key and certificate
  execute 'generate_root_ca_key' do
    command <<-EOH
      openssl req -new -x509 -nodes \
        -keyout #{new_resource.certs_dir}/CAs/private.key \
        -out #{new_resource.certs_dir}/CAs/public.crt \
        -days #{new_resource.ca_validity_days} \
        -subj "/CN=#{new_resource.ca_common_name}"
    EOH
    creates "#{new_resource.certs_dir}/CAs/private.key"
    not_if { ::File.exist?("#{new_resource.certs_dir}/CAs/private.key") && ::File.exist?("#{new_resource.certs_dir}/CAs/public.crt") }
    notifies :run, 'execute[set_root_ca_key_permissions]', :immediately
  end

  execute 'set_root_ca_key_permissions' do
    command "chmod 600 #{new_resource.certs_dir}/CAs/*"
    action :nothing
  end

  # Generate Server private key
  execute 'generate_server_key' do
    command "openssl genrsa -out #{new_resource.certs_dir}/server/server.key #{new_resource.key_size}"
    creates "#{new_resource.certs_dir}/server/server.key"
    not_if { ::File.exist?("#{new_resource.certs_dir}/server/server.key") }
    notifies :run, 'execute[set_server_key_permissions]', :immediately
  end

  execute 'set_server_key_permissions' do
    command "chmod 600 #{new_resource.certs_dir}/server/server.key && chown #{new_resource.owner}:#{new_resource.group} #{new_resource.certs_dir}/server/server.key"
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
    not_if { ::File.exist?("#{new_resource.certs_dir}/san.cnf") }
  end

  # Generate Server certificate signing request with SAN
  execute 'generate_server_csr' do
    command <<-EOH
      openssl req -new \
        -key #{new_resource.certs_dir}/server/server.key \
        -out #{new_resource.certs_dir}/server.csr \
        -config #{new_resource.certs_dir}/san.cnf
    EOH
    creates "#{new_resource.certs_dir}/server.csr"
    not_if { ::File.exist?("#{new_resource.certs_dir}/server/server.crt") }
  end

  # Generate Server certificate signed by Root CA with SAN
  execute 'generate_server_cert' do
    command <<-EOH
      openssl x509 -req -days #{new_resource.cert_validity_days} \
        -in #{new_resource.certs_dir}/server.csr \
        -CA #{new_resource.certs_dir}/CAs/public.crt \
        -CAkey #{new_resource.certs_dir}/CAs/private.key  \
        -CAcreateserial \
        -out #{new_resource.certs_dir}/server/server.crt \
        -extensions v3_req -extfile #{new_resource.certs_dir}/san.cnf
    EOH
    creates "#{new_resource.certs_dir}/server/server.crt"
    not_if { ::File.exist?("#{new_resource.certs_dir}/server/server.crt") }
  end

  # Generate Client private key
  execute 'generate_client_key' do
    command "openssl genrsa -out #{new_resource.certs_dir}/client/client.key #{new_resource.key_size}"
    creates "#{new_resource.certs_dir}/client/client.key"
    not_if { ::File.exist?("#{new_resource.certs_dir}/client/client.key") }
    notifies :run, 'execute[set_client_key_permissions]', :immediately
  end

  execute 'set_client_key_permissions' do
    command "chmod 600 #{new_resource.certs_dir}/client/client.key && chown #{new_resource.owner}:#{new_resource.group} #{new_resource.certs_dir}/client/client.key"
    action :nothing
  end

  # Generate Client certificate signing request
  execute 'generate_client_csr' do
    command <<-EOH
      openssl req -new \
        -key #{new_resource.certs_dir}/client/client.key \
        -out #{new_resource.certs_dir}/client.csr \
        -subj "/CN=#{new_resource.client_common_name}"
    EOH
    creates "#{new_resource.certs_dir}/client.csr"
    not_if { ::File.exist?("#{new_resource.certs_dir}/client/client.crt") }
  end

  # Generate Client certificate signed by Root CA
  execute 'generate_client_cert' do
    command <<-EOH
      openssl x509 -req -days #{new_resource.cert_validity_days} \
        -in #{new_resource.certs_dir}/client.csr \
        -CA #{new_resource.certs_dir}/CAs/public.crt \
        -CAkey #{new_resource.certs_dir}/CAs/private.key  \
        -CAcreateserial \
        -out #{new_resource.certs_dir}/client/client.crt
    EOH
    creates "#{new_resource.certs_dir}/client/client.crt"
    not_if { ::File.exist?("#{new_resource.certs_dir}/client/client.crt") }
  end

  # Clean up CSR files
  %w(server.csr client.csr).each do |csr|
    file "#{new_resource.certs_dir}/#{csr}" do
      action :delete
      only_if { ::File.exist?("#{new_resource.certs_dir}/server.csr") || ::File.exist?("#{new_resource.certs_dir}/client.csr") }
    end
  end

  # Set appropriate permissions on certificate files
  %w(CAs/public.crt server/server.crt client/client.crt).each do |cert_file|
    file "#{new_resource.certs_dir}/#{cert_file}" do
      owner new_resource.owner
      group new_resource.group
      mode '0644'
    end
  end
end

action :combine do
  execute 'combine_mongo_pem' do
    command <<-EOH
      cat #{new_resource.certs_dir}/server/server.key \
          #{new_resource.certs_dir}/server/server.crt \
          #{new_resource.certs_dir}/CAs/public.crt \
          > #{new_resource.certs_dir}/mongodb.pem
    EOH
    notifies :run, 'execute[set_mongo_pem_permissions]', :immediately
    not_if { ::File.exist?("#{new_resource.certs_dir}/mongodb.pem") }
  end

  execute 'set_mongo_pem_permissions' do
    command " chmod 600 #{new_resource.certs_dir}/mongodb.pem && chown #{new_resource.owner}:#{new_resource.group} #{new_resource.certs_dir}/mongodb.pem"
    action :nothing
  end

  execute 'combine_CA_pem' do
    command <<-EOH
      cat #{new_resource.certs_dir}/CAs/private.key \
          #{new_resource.certs_dir}/CAs/public.crt \
          > #{new_resource.certs_dir}/rootCA.pem
    EOH
    notifies :run, 'execute[set_CA_pem_permissions]', :immediately
    not_if { ::File.exist?("#{new_resource.certs_dir}/rootCA.pem") }
  end

  execute 'set_CA_pem_permissions' do 
    command " chmod 600 #{new_resource.certs_dir}/rootCA.pem && chown #{new_resource.owner}:#{new_resource.group} #{new_resource.certs_dir}/rootCA.pem"
    action :nothing
  end

  execute 'combine_client_pem' do
    command <<-EOH
      cat #{new_resource.certs_dir}/client/client.crt \
          #{new_resource.certs_dir}/client/client.key \
          > #{new_resource.certs_dir}/client.pem
    EOH
    notifies :run, 'execute[set_client_pem_permissions]', :immediately
    not_if { ::File.exist?("#{new_resource.certs_dir}/client.pem") }
  end

  execute 'set_client_pem_permissions' do
    command " chmod 600 #{new_resource.certs_dir}/client.pem && chown #{new_resource.owner}:#{new_resource.group} #{new_resource.certs_dir}/client.pem"
    action :nothing
  end
end

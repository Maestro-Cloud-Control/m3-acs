provides :mongo_certs # creates  custom resource
unified_mode true # everything inside the resource happens in converge time and not in compile (helps not to break logic)
property :certs_dir, String, name_property: true
property :ca_common_name, String, default: 'MongoDB Cluster Cluster Root CA'
property :server_common_name, String, default: lazy { "MongoDB Cluster #{node['fqdn']} Server Certificate" }
property :client_common_name, String, default: 'MongoDB Client Client Certificate'
property :key_size, Integer, default: 2048
property :ca_validity_days, Integer, default: 3650
property :cert_validity_days, Integer, default: 365
property :owner, String, default: 'mongodb'
property :group, String, default: 'mongodb'
property :domain, String, default: 'service.example.com'
property :san_dns, Array, default: lazy { [node['fqdn']] } #  lazy - generate in run time // creatList of DNS names for SAN

action :prepare do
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
end

action :create do
  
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
  end

  # Generate Server private key
  execute 'generate_server_key' do
    command "openssl genrsa -out #{new_resource.certs_dir}/server/server.key #{new_resource.key_size}"
    creates "#{new_resource.certs_dir}/server/server.key"
  end

  # Generate SAN configuration file
  template "#{new_resource.certs_dir}/san.cnf" do
    source 'san.cnf.erb'
    owner new_resource.owner
    group new_resource.group
    mode '0644'
    variables(
      domain: new_resource.domain
    )
    action :create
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
  end

  # Generate Client private key
  execute 'generate_client_key' do
    command "openssl genrsa -out #{new_resource.certs_dir}/client/client.key #{new_resource.key_size}"
    creates "#{new_resource.certs_dir}/client/client.key"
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
  end

  # Clean up CSR files
  %w(server.csr client.csr).each do |csr|
    file "#{new_resource.certs_dir}/#{csr}" do
      action :delete
      only_if { ::File.exist?("#{new_resource.certs_dir}/server.csr") || ::File.exist?("#{new_resource.certs_dir}/client.csr") }
    end
  end

  # Generate keyfile for internal cluster auth  
  execute 'generate_keyfile' do
    command "openssl rand -base64 756 > #{new_resource.certs_dir}/mongo-key.pem"
    creates "#{new_resource.certs_dir}/mongo-key.pem"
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
    creates "#{new_resource.certs_dir}/mongodb.pem"
  end

  execute 'combine_client_pem' do
    command <<-EOH
      cat #{new_resource.certs_dir}/client/client.crt \
          #{new_resource.certs_dir}/client/client.key \
          > #{new_resource.certs_dir}/client.pem
    EOH
    creates "#{new_resource.certs_dir}/client.pem"
  end
end

action :set_permission do
  set_permissions("#{new_resource.certs_dir}/mongo-key.pem", '0400')

  %w(
    CAs/private.key server/server.key mongodb.pem client.pem client/client.key
  ).each do |cert|
    set_permissions("#{new_resource.certs_dir}/#{cert}", '0600')
  end

  %w( CAs/public.crt server/server.crt client/client.crt
  ).each do |cert|
    set_permissions("#{new_resource.certs_dir}/#{cert}", '0644')
  end
end 

action_class do
  def set_permissions(path, mode, owner = new_resource.owner, group = new_resource.group)
    file path do
      owner owner
      group group
      mode mode
      only_if { ::File.exist?(path) }
    end
  end
end  


provides :cluster_certs
unified_mode true

property :certs_dir, String, name_property: true
property :cluster_nodes, Hash, required: true
property :domain, String, required: true
property :owner, String, default: 'root'
property :group, String, default: 'root'
property :ca_validity_days, Integer, default: 3650
property :cert_validity_days, Integer, default: 3650
property :key_size, Integer, default: 2048

action :create do
  # Create main certificates directory
  directory new_resource.certs_dir do
    owner new_resource.owner
    group new_resource.group
    mode '0755'
    recursive true
    action :create
  end

  # Generate Root CA certificate (will be shared by all nodes)
  execute 'generate root CA' do
    command <<-EOH
      openssl genrsa -out #{new_resource.certs_dir}/rootCA.key 4096
      openssl req -x509 -new -nodes \
        -key #{new_resource.certs_dir}/rootCA.key \
        -sha256 -days #{new_resource.ca_validity_days} \
        -out #{new_resource.certs_dir}/rootCA.crt \
        -subj "/CN=PostgreSQL Patroni Cluster Root CA"
      chmod 600 #{new_resource.certs_dir}/rootCA.key
      chmod 644 #{new_resource.certs_dir}/rootCA.crt
    EOH
    creates "#{new_resource.certs_dir}/rootCA.crt"
    action :run
  end

  # Generate certificates for each node in the cluster
  new_resource.cluster_nodes['all_nodes'].each do |node_info|
    node_id = node_info['node_id']
    node_dns = node_info['dns_name']
    node_fqdn = node_info['fqdn']
    
    # Create directory for this node's certificates
    directory "#{new_resource.certs_dir}/#{node_id}" do
      owner new_resource.owner
      group new_resource.group
      mode '0755'
      action :create
    end

    # Create SAN configuration file for this node
    template "#{new_resource.certs_dir}/#{node_id}/san.cnf" do
      source 'san.cnf.erb'
      cookbook 'postgresql_patroni_cluster'
      owner new_resource.owner
      group new_resource.group
      mode '0644'
      variables(
        domain: new_resource.domain,
        san_dns: if node_id.start_with?('psql')
                   haproxy_dns = new_resource.domain.start_with?('-') ? "postgresql#{new_resource.domain}" : "postgresql.#{new_resource.domain}"
                   [node_fqdn, node_dns, haproxy_dns]
                 else
                   [node_fqdn, node_dns]
                 end
      )
      action :create
    end

    # Generate private key for this node
    execute "generate key for #{node_id}" do
      command <<-EOH
        openssl genrsa -out #{new_resource.certs_dir}/#{node_id}/server.key #{new_resource.key_size}
        chmod 600 #{new_resource.certs_dir}/#{node_id}/server.key
        chown #{new_resource.owner}:#{new_resource.group} #{new_resource.certs_dir}/#{node_id}/server.key
      EOH
      creates "#{new_resource.certs_dir}/#{node_id}/server.key"
      action :run
    end

    # Generate CSR for this node
    execute "generate CSR for #{node_id}" do
      command <<-EOH
        openssl req -new \
          -key #{new_resource.certs_dir}/#{node_id}/server.key \
          -out #{new_resource.certs_dir}/#{node_id}/server.csr \
          -config #{new_resource.certs_dir}/#{node_id}/san.cnf
      EOH
      creates "#{new_resource.certs_dir}/#{node_id}/server.csr"
      action :run
    end

    # Generate certificate signed by Root CA
    execute "generate certificate for #{node_id}" do
      command <<-EOH
        openssl x509 -req -days #{new_resource.cert_validity_days} \
          -in #{new_resource.certs_dir}/#{node_id}/server.csr \
          -CA #{new_resource.certs_dir}/rootCA.crt \
          -CAkey #{new_resource.certs_dir}/rootCA.key \
          -CAcreateserial \
          -out #{new_resource.certs_dir}/#{node_id}/server.crt \
          -extensions v3_req -extfile #{new_resource.certs_dir}/#{node_id}/san.cnf
        chmod 644 #{new_resource.certs_dir}/#{node_id}/server.crt
        chown #{new_resource.owner}:#{new_resource.group} #{new_resource.certs_dir}/#{node_id}/server.crt
      EOH
      creates "#{new_resource.certs_dir}/#{node_id}/server.crt"
      action :run
    end

    # Copy Root CA to each node's directory for convenience
    file "#{new_resource.certs_dir}/#{node_id}/rootCA.crt" do
      content lazy { ::File.read("#{new_resource.certs_dir}/rootCA.crt") }
      owner new_resource.owner
      group new_resource.group
      mode '0644'
      action :create
    end

    # Clean up CSR file
    file "#{new_resource.certs_dir}/#{node_id}/server.csr" do
      action :delete
      only_if { ::File.exist?("#{new_resource.certs_dir}/#{node_id}/server.crt") }
    end

    # For HAProxy, create combined PEM file
    if node_id == 'haproxy'
      execute "create haproxy pem for #{node_id}" do
        command "cat #{new_resource.certs_dir}/#{node_id}/server.crt #{new_resource.certs_dir}/#{node_id}/server.key > #{new_resource.certs_dir}/#{node_id}/haproxy.pem"
        creates "#{new_resource.certs_dir}/#{node_id}/haproxy.pem"
        action :run
      end

      file "#{new_resource.certs_dir}/#{node_id}/haproxy.pem" do
        owner new_resource.owner
        group new_resource.group
        mode '0600'
      end
    end

    Chef::Log.info("Generated SSL certificates for node: #{node_id} (#{node_dns})")
  end

  # Generate client certificates for applications
  directory "#{new_resource.certs_dir}/client" do
    owner new_resource.owner
    group new_resource.group
    mode '0755'
    action :create
  end

  execute 'generate client key' do
    command <<-EOH
      openssl genrsa -out #{new_resource.certs_dir}/client/client.key #{new_resource.key_size}
      chmod 600 #{new_resource.certs_dir}/client/client.key
    EOH
    creates "#{new_resource.certs_dir}/client/client.key"
    action :run
  end

  execute 'generate client CSR' do
    command <<-EOH
      openssl req -new \
        -key #{new_resource.certs_dir}/client/client.key \
        -out #{new_resource.certs_dir}/client/client.csr \
        -subj "/CN=PostgreSQL Patroni Cluster Client"
    EOH
    creates "#{new_resource.certs_dir}/client/client.csr"
    action :run
  end

  execute 'generate client certificate' do
    command <<-EOH
      openssl x509 -req -days #{new_resource.cert_validity_days} \
        -in #{new_resource.certs_dir}/client/client.csr \
        -CA #{new_resource.certs_dir}/rootCA.crt \
        -CAkey #{new_resource.certs_dir}/rootCA.key \
        -CAcreateserial \
        -out #{new_resource.certs_dir}/client/client.crt
      chmod 644 #{new_resource.certs_dir}/client/client.crt
    EOH
    creates "#{new_resource.certs_dir}/client/client.crt"
    action :run
  end

  file "#{new_resource.certs_dir}/client/client.csr" do
    action :delete
    only_if { ::File.exist?("#{new_resource.certs_dir}/client/client.crt") }
  end

  file "#{new_resource.certs_dir}/client/rootCA.crt" do
    content lazy { ::File.read("#{new_resource.certs_dir}/rootCA.crt") }
    owner new_resource.owner
    group new_resource.group
    mode '0644'
    action :create
  end

  Chef::Log.info("All SSL certificates generated successfully")
  Chef::Log.info("Certificates are stored in: #{new_resource.certs_dir}")
  Chef::Log.info("Each node has its own subdirectory with server.crt, server.key, and rootCA.crt")
end

action :delete do
  directory new_resource.certs_dir do
    recursive true
    action :delete
  end
end

provides :ssl_certs
unified_mode true

property :ca_name, String, description: 'Name for the CA certificate (required for :create_ca action)'
property :output_dir, String, required: true, description: 'Directory to store CA certificate and key'
property :ca_dir, String, description: 'Directory where CA certificate and key are located (defaults to output_dir)'
property :cluster, [true, false], default: false, description: 'Whether this is a cluster setup'
property :node_id, String, default: '1', description: 'Node ID in the cluster (1 = leader/CA generator)'
property :ca_node_id, String, default: '1', description: 'Node ID that should generate/store the CA in cluster mode'
property :unique_id, String, description: 'Unique identifier for the cluster (for Chef search, required for cluster mode)'
property :role_name, String, description: 'Chef role name for searching cluster nodes (required for cluster mode)'
property :key_size, Integer, default: 4096, description: 'RSA key size for CA'
property :validity_days, Integer, default: 3650, description: 'CA certificate validity in days'
property :country, String, default: 'US', description: 'Country for certificate subject'
property :state, String, default: 'State', description: 'State for certificate subject'
property :city, String, default: 'City', description: 'City for certificate subject'
property :organization, String, default: 'Organization', description: 'Organization for certificate subject'
property :owner, String, default: 'root', description: 'Owner of certificate files'
property :group, String, default: 'root', description: 'Group of certificate files'

# CA filename properties
property :ca_cert_filename, String, default: 'ca.crt', description: 'Filename for CA certificate'
property :ca_key_filename, String, default: 'ca.key', description: 'Filename for CA private key'

# Certificate generation properties
property :common_name, String, description: 'Common Name (CN) for the certificate'
property :san_dns, Array, default: [], description: 'Subject Alternative Names (DNS names)'
property :san_ip, Array, default: [], description: 'Subject Alternative Names (IP addresses)'
property :cert_validity_days, Integer, default: 365, description: 'Certificate validity in days'
property :cert_name, String, default: 'server', description: 'Output filename prefix (deprecated, use cert_filename and key_filename instead)'
property :cert_filename, String, description: 'Certificate filename (defaults to cert_name.crt)'
property :key_filename, String, description: 'Private key filename (defaults to cert_name.key)'

action :create_ca do
  # Validate required properties for this action
  unless new_resource.ca_name
    raise "Property 'ca_name' is required for action :create_ca"
  end
  
  if new_resource.cluster && (!new_resource.unique_id || !new_resource.role_name)
    raise "Properties 'unique_id' and 'role_name' are required for cluster mode"
  end
  
  # Create output directory
  directory new_resource.output_dir do
    owner new_resource.owner
    group new_resource.group
    mode '0755'
    recursive true
    action :create
  end

  if !new_resource.cluster || new_resource.node_id == new_resource.ca_node_id
    # Generate CA certificate on standalone or cluster node 1
    ruby_block "Generate CA certificate: #{new_resource.ca_name}" do
      block do
        require 'openssl'
        
        ca_key_path = "#{new_resource.output_dir}/#{new_resource.ca_key_filename}"
        ca_cert_path = "#{new_resource.output_dir}/#{new_resource.ca_cert_filename}"
        
        # Generate CA private key
        Chef::Log.info("Generating CA private key (#{new_resource.key_size} bits)")
        ca_key = OpenSSL::PKey::RSA.new(new_resource.key_size)
        ::File.write(ca_key_path, ca_key.to_pem)
        ::File.chmod(0600, ca_key_path)
        ::File.chown(Etc.getpwnam(new_resource.owner).uid, Etc.getgrnam(new_resource.group).gid, ca_key_path)
        
        # Generate CA certificate
        Chef::Log.info("Generating CA certificate: #{new_resource.ca_name}")
        ca_cert = OpenSSL::X509::Certificate.new
        ca_cert.version = 2
        ca_cert.serial = 1
        ca_cert.subject = OpenSSL::X509::Name.parse(
          "/C=#{new_resource.country}/ST=#{new_resource.state}/L=#{new_resource.city}/O=#{new_resource.organization}/CN=#{new_resource.ca_name}"
        )
        ca_cert.issuer = ca_cert.subject
        ca_cert.public_key = ca_key.public_key
        ca_cert.not_before = Time.now
        ca_cert.not_after = Time.now + (new_resource.validity_days * 24 * 60 * 60)
        
        # CA extensions
        ef = OpenSSL::X509::ExtensionFactory.new
        ef.subject_certificate = ca_cert
        ef.issuer_certificate = ca_cert
        ca_cert.add_extension(ef.create_extension('basicConstraints', 'CA:TRUE', true))
        ca_cert.add_extension(ef.create_extension('keyUsage', 'keyCertSign, cRLSign', true))
        ca_cert.add_extension(ef.create_extension('subjectKeyIdentifier', 'hash', false))
        ca_cert.add_extension(ef.create_extension('authorityKeyIdentifier', 'keyid:always', false))
        
        ca_cert.sign(ca_key, OpenSSL::Digest::SHA256.new)
        
        ::File.write(ca_cert_path, ca_cert.to_pem)
        ::File.chmod(0644, ca_cert_path)
        ::File.chown(Etc.getpwnam(new_resource.owner).uid, Etc.getgrnam(new_resource.group).gid, ca_cert_path)
        
        Chef::Log.info("CA certificate and key generated successfully at #{new_resource.output_dir}")
        
        # Store CA in node attributes for cluster sharing (if cluster mode)
        if new_resource.cluster
          node.normal['shared'] ||= {}
          node.normal['shared']['ca_cert'] = ::File.read(ca_cert_path)
          node.normal['shared']['ca_key'] = ::File.read(ca_key_path)
          node.normal['shared']['ca_ready'] = 'true'
          node.save
          Chef::Log.info("CA certificate stored in node attributes for cluster sharing")
        end
      end
      not_if { ::File.exist?("#{new_resource.output_dir}/#{new_resource.ca_cert_filename}") && ::File.exist?("#{new_resource.output_dir}/#{new_resource.ca_key_filename}") }
    end
  else
    # Retrieve CA from node 1 in cluster
    ruby_block "Wait for CA certificate from node 1: #{new_resource.ca_name}" do
      block do
        require 'chef/search/query'
        
        query = Chef::Search::Query.new
        max_iterations = 30
        iteration_timeout = 10
        iteration = 0
        ca_ready = false
        
        Chef::Log.info("Waiting for CA certificate from cluster node 1")
        
        until ca_ready || iteration >= max_iterations
          iteration += 1
          search_result = query.search(
            :node, 
            "roles:#{new_resource.role_name} AND shared_ca_ready:true AND metadata_#{new_resource.role_name}_unique_id:#{new_resource.unique_id} AND metadata_#{new_resource.role_name}_node_id:#{new_resource.ca_node_id}"
          )
          
          Chef::Log.info("Iteration #{iteration}/#{max_iterations}: Searching for CA from node 1")
          
          unless search_result.first.empty?
            leader_node = search_result.first.first
            ca_cert_content = leader_node['shared']['ca_cert']
            ca_key_content = leader_node['shared']['ca_key']
            
            if ca_cert_content && ca_key_content
              ca_ready = true
              
              # Write CA certificate
              ca_cert_path = "#{new_resource.output_dir}/#{new_resource.ca_cert_filename}"
              ::File.write(ca_cert_path, ca_cert_content)
              ::File.chmod(0644, ca_cert_path)
              ::File.chown(Etc.getpwnam(new_resource.owner).uid, Etc.getgrnam(new_resource.group).gid, ca_cert_path)
              
              # Write CA key
              ca_key_path = "#{new_resource.output_dir}/#{new_resource.ca_key_filename}"
              ::File.write(ca_key_path, ca_key_content)
              ::File.chmod(0600, ca_key_path)
              ::File.chown(Etc.getpwnam(new_resource.owner).uid, Etc.getgrnam(new_resource.group).gid, ca_key_path)
              
              Chef::Log.info("CA certificate and key retrieved successfully from node 1")
            end
          end
          
          unless ca_ready
            Chef::Log.warn("CA not ready yet, waiting #{iteration_timeout} seconds...")
            sleep iteration_timeout unless iteration >= max_iterations
          end
        end
        
        unless ca_ready
          Chef::Log.error("Timeout: Could not retrieve CA certificate from node 1 after #{max_iterations} iterations")
          raise "Timeout waiting for CA certificate from cluster leader"
        end
      end
      not_if { ::File.exist?("#{new_resource.output_dir}/#{new_resource.ca_cert_filename}") && ::File.exist?("#{new_resource.output_dir}/#{new_resource.ca_key_filename}") }
    end
  end
end

action :generate_cert do
  # Create output directory
  directory new_resource.output_dir do
    owner new_resource.owner
    group new_resource.group
    mode '0755'
    recursive true
    action :create
  end

  ruby_block "Generate certificate: #{new_resource.cert_name}" do
    block do
      require 'openssl'
      
      # Determine filenames (use cert_filename/key_filename if provided, otherwise use cert_name pattern)
      cert_file = new_resource.cert_filename || "#{new_resource.cert_name}.crt"
      key_file = new_resource.key_filename || "#{new_resource.cert_name}.key"
      
      # Use ca_dir if specified, otherwise use output_dir
      ca_directory = new_resource.ca_dir || new_resource.output_dir
      ca_key_path = "#{ca_directory}/#{new_resource.ca_key_filename}"
      ca_cert_path = "#{ca_directory}/#{new_resource.ca_cert_filename}"
      cert_key_path = "#{new_resource.output_dir}/#{key_file}"
      cert_crt_path = "#{new_resource.output_dir}/#{cert_file}"
      
      # Validate CA exists
      unless ::File.exist?(ca_key_path) && ::File.exist?(ca_cert_path)
        error_msg = "CA certificate or key not found in #{ca_directory}. Please run action :create_ca first."
        Chef::Log.error(error_msg)
        Chef::Log.error("Expected files: #{ca_cert_path}, #{ca_key_path}")
        raise error_msg
      end
      
      # Load CA
      begin
        ca_key = OpenSSL::PKey::RSA.new(::File.read(ca_key_path))
        ca_cert = OpenSSL::X509::Certificate.new(::File.read(ca_cert_path))
        Chef::Log.info("CA loaded successfully from #{ca_directory}")
      rescue => e
        error_msg = "Failed to load CA certificate or key: #{e.message}"
        Chef::Log.error(error_msg)
        raise error_msg
      end
      
      # Generate certificate key
      Chef::Log.info("Generating certificate key for #{new_resource.cert_name} (#{new_resource.key_size} bits)")
      cert_key = OpenSSL::PKey::RSA.new(new_resource.key_size)
      ::File.write(cert_key_path, cert_key.to_pem)
      ::File.chmod(0600, cert_key_path)
      ::File.chown(Etc.getpwnam(new_resource.owner).uid, Etc.getgrnam(new_resource.group).gid, cert_key_path)
      
      # Generate certificate
      if new_resource.common_name
        Chef::Log.info("Generating certificate for CN: #{new_resource.common_name}")
      else
        Chef::Log.info("Generating certificate without CN (SAN-only certificate)")
      end
      
      cert = OpenSSL::X509::Certificate.new
      cert.version = 2
      cert.serial = Random.rand(1..1000000)
      
      # Build subject - include CN only if provided
      subject_parts = "/C=#{new_resource.country}/ST=#{new_resource.state}/L=#{new_resource.city}/O=#{new_resource.organization}"
      subject_parts += "/CN=#{new_resource.common_name}" if new_resource.common_name
      
      cert.subject = OpenSSL::X509::Name.parse(subject_parts)
      cert.issuer = ca_cert.subject
      cert.public_key = cert_key.public_key
      cert.not_before = Time.now
      cert.not_after = Time.now + (new_resource.cert_validity_days * 24 * 60 * 60)
      
      # Certificate extensions
      ef = OpenSSL::X509::ExtensionFactory.new
      ef.subject_certificate = cert
      ef.issuer_certificate = ca_cert
      
      cert.add_extension(ef.create_extension('basicConstraints', 'CA:FALSE', true))
      cert.add_extension(ef.create_extension('keyUsage', 'digitalSignature, keyEncipherment', true))
      cert.add_extension(ef.create_extension('extendedKeyUsage', 'serverAuth, clientAuth', false))
      cert.add_extension(ef.create_extension('subjectKeyIdentifier', 'hash', false))
      cert.add_extension(ef.create_extension('authorityKeyIdentifier', 'keyid:always', false))
      
      # Add Subject Alternative Names (SAN)
      san_entries = []
      new_resource.san_dns.each { |dns| san_entries << "DNS:#{dns}" }
      new_resource.san_ip.each { |ip| san_entries << "IP:#{ip}" }
      
      if !san_entries.empty?
        cert.add_extension(ef.create_extension('subjectAltName', san_entries.join(','), false))
        Chef::Log.info("Added SANs: #{san_entries.join(', ')}")
      else
        Chef::Log.warn("No SANs provided - consider adding DNS or IP SANs for better certificate compatibility")
      end
      
      # Sign certificate with CA
      cert.sign(ca_key, OpenSSL::Digest::SHA256.new)
      
      ::File.write(cert_crt_path, cert.to_pem)
      ::File.chmod(0644, cert_crt_path)
      ::File.chown(Etc.getpwnam(new_resource.owner).uid, Etc.getgrnam(new_resource.group).gid, cert_crt_path)
      
      Chef::Log.info("Certificate #{new_resource.cert_name} generated and signed successfully")
      Chef::Log.info("  CN: #{new_resource.common_name || 'None (SAN-only)'}")
      Chef::Log.info("  Key: #{cert_key_path}")
      Chef::Log.info("  Certificate: #{cert_crt_path}")
      Chef::Log.info("  Valid for: #{new_resource.cert_validity_days} days")
    end
    not_if do
      cert_file = new_resource.cert_filename || "#{new_resource.cert_name}.crt"
      key_file = new_resource.key_filename || "#{new_resource.cert_name}.key"
      ::File.exist?("#{new_resource.output_dir}/#{cert_file}") && ::File.exist?("#{new_resource.output_dir}/#{key_file}")
    end
  end
end

# Custom resource to interact with Vault PKI for certificate management
# Supports generating/retrieving certificates from Vault PKI engine or KV engine
provides :vault_certificates
unified_mode true

property :certificate_type, String,
  required: true,
  equal_to: ['external', 'subdomain', 'mtls'],
  description: 'Type of certificate to generate or retrieve'

property :pki_server_uri, String,
  required: true,
  description: 'URI of the Vault PKI server (e.g., https://vault.example.com:8200)'

property :access_token, String,
  required: true,
  sensitive: true,
  description: 'Vault access token for authentication'

property :fqdn, String,
  required: false,
  description: 'Fully qualified domain name - required for subdomain and mtls certificate types'

property :output_dir, String,
  default: '/etc/ssl/certs',
  description: 'Directory where certificates will be written'

property :cert_filename, String,
  default: lazy { "#{fqdn}.crt" },
  description: 'Filename for the certificate file'

property :key_filename, String,
  default: lazy { "#{fqdn}.key" },
  description: 'Filename for the private key file'

property :ca_filename, String,
  default: 'ca.crt',
  description: 'Filename for the CA certificate file'

property :owner, String,
  default: 'root',
  description: 'Owner of the certificate files'

property :group, String,
  default: 'root',
  description: 'Group of the certificate files'

property :mode, String,
  default: '0644',
  description: 'File mode for certificate files (keys will use 0600)'

property :sensitive, [true, false],
  default: true,
  description: 'Mark certificate resources as sensitive to avoid logging content'

# Additional optional properties for PKI configuration
property :pki_role, String,
  default: lazy { certificate_type },
  description: 'PKI role name in Vault'

property :pki_mount_path, String,
  default: 'pki_int',
  description: 'Vault PKI intermediate mount path (certificates signed by intermediate CA)'

property :root_pki_mount_path, String,
  default: 'pki',
  description: 'Vault PKI root mount path (for retrieving root CA certificate)'

property :kv_mount_path, String,
  default: 'external-certs',
  description: 'Vault KV engine mount path for external certificates'

property :kv_secret_path, String,
  default: lazy { fqdn },
  description: 'Path to the secret in KV engine (domain/FQDN)'

property :ttl, String,
  default: '8760h',
  description: 'Certificate TTL (e.g., 8760h for 1 year)'

property :alt_names, [String, Array],
  default: [],
  description: 'Alternative names (SANs) for the certificate',
  coerce: proc { |val| val.is_a?(String) ? [val] : val }

property :ip_sans, [String, Array],
  default: [],
  description: 'IP Subject Alternative Names',
  coerce: proc { |val| val.is_a?(String) ? [val] : val }

property :disable_common_name, [true, false],
  default: false,
  description: 'Skip common_name in certificate request (mtls only, requires alt_names)'

# Note: Idempotency is handled via guards in the :create action
# The ruby_block will only execute if certificates don't exist or are expired

action :create do
  # Validate FQDN requirement for subdomain and mtls types
  if ['subdomain', 'mtls'].include?(new_resource.certificate_type) && !new_resource.disable_common_name && (new_resource.fqdn.nil? || new_resource.fqdn.empty?)
    raise "fqdn property is required for certificate_type '#{new_resource.certificate_type}' unless disable_common_name is true"
  end
  
  # Validate that alt_names is provided when disable_common_name is true
  if new_resource.disable_common_name && (new_resource.alt_names.nil? || new_resource.alt_names.empty?)
    raise "alt_names property is required when disable_common_name is true"
  end

  # Ensure output directory exists
  directory new_resource.output_dir do
    owner new_resource.owner
    group new_resource.group
    mode '0755'
    recursive true
    action :create
  end

  # Certificate generation/retrieval from Vault
  ruby_block "Retrieve certificate from Vault - #{new_resource.name}" do
    block do
      cert_data = case new_resource.certificate_type
      when 'external'
        Chef::Log.info("Retrieving external certificate from KV engine")
        retrieve_from_kv_engine(new_resource)
        
      when 'subdomain', 'mtls'
        Chef::Log.info("Generating #{new_resource.certificate_type} certificate from PKI engine for #{new_resource.fqdn}")
        generate_from_pki_engine(new_resource)
      end
      
      # Store certificate data in node run_state for file resources
      node.run_state["vault_cert_#{new_resource.name}"] = cert_data
    end
    not_if do
      cert_file = ::File.join(new_resource.output_dir, new_resource.cert_filename)
      key_file = ::File.join(new_resource.output_dir, new_resource.key_filename)
      
      if ::File.exist?(cert_file) && ::File.exist?(key_file)
        begin
          require 'openssl'
          cert_content = ::File.read(cert_file)
          cert = OpenSSL::X509::Certificate.new(cert_content)
          
          # Check if certificate is still valid
          if cert.not_after > Time.now
            Chef::Log.info("Certificate at #{cert_file} is valid until #{cert.not_after}, skipping Vault request")
            true  # Skip the ruby_block
          else
            Chef::Log.info("Certificate expired on #{cert.not_after}, will request new certificate")
            false  # Execute the ruby_block
          end
        rescue => e
          Chef::Log.warn("Could not validate existing certificate: #{e.message}, will request new certificate")
          false  # Execute the ruby_block on error
        end
      else
        Chef::Log.info("Certificate files not found, will request from Vault")
        false  # Execute the ruby_block
      end
    end
  end
  
  # Write certificate file
  file ::File.join(new_resource.output_dir, new_resource.cert_filename) do
    content lazy { node.run_state["vault_cert_#{new_resource.name}"]['certificate'] }
    owner new_resource.owner
    group new_resource.group
    mode new_resource.mode
    sensitive new_resource.sensitive
    action :create
    only_if { node.run_state["vault_cert_#{new_resource.name}"] }
  end
  
  # Write private key file
  file ::File.join(new_resource.output_dir, new_resource.key_filename) do
    content lazy { node.run_state["vault_cert_#{new_resource.name}"]['private_key'] }
    owner new_resource.owner
    group new_resource.group
    mode '0600'
    sensitive new_resource.sensitive
    action :create
    only_if { node.run_state["vault_cert_#{new_resource.name}"] }
  end
  
  # Write CA certificate file
  file ::File.join(new_resource.output_dir, new_resource.ca_filename) do
    content lazy { node.run_state["vault_cert_#{new_resource.name}"]['issuing_ca'] }
    owner new_resource.owner
    group new_resource.group
    mode new_resource.mode
    sensitive new_resource.sensitive
    action :create
    only_if { node.run_state["vault_cert_#{new_resource.name}"] && node.run_state["vault_cert_#{new_resource.name}"]['issuing_ca'] }
  end
end

action :delete do
  # Remove certificate files
  [new_resource.cert_filename, new_resource.key_filename, new_resource.ca_filename].each do |filename|
    file ::File.join(new_resource.output_dir, filename) do
      action :delete
    end
  end
end

action_class do
  # Helper method to check if certificate is expired
  def certificate_expired?(cert_path)
    return true unless ::File.exist?(cert_path)
    
    begin
      require 'openssl'
      cert_content = ::File.read(cert_path)
      cert = OpenSSL::X509::Certificate.new(cert_content)
      
      # Check if certificate has expired
      if cert.not_after < Time.now
        Chef::Log.warn("Certificate at #{cert_path} expired on #{cert.not_after}")
        return true
      end
      
      # Check if certificate will expire within 7 days (optional warning)
      days_until_expiry = (cert.not_after - Time.now) / 86400
      if days_until_expiry < 7
        Chef::Log.warn("Certificate at #{cert_path} will expire in #{days_until_expiry.round(1)} days")
      end
      
      false
    rescue OpenSSL::X509::CertificateError => e
      Chef::Log.error("Failed to parse certificate at #{cert_path}: #{e.message}")
      return true  # Treat unparseable certificates as expired
    rescue => e
      Chef::Log.error("Error checking certificate expiry: #{e.message}")
      return true
    end
  end
  
  # Create HTTP client for Vault API requests
  def create_http_client(uri_string)
    require 'net/http'
    require 'uri'
    require 'json'
    require 'openssl'
    
    uri = URI.parse(uri_string)
    http = Net::HTTP.new(uri.host, uri.port)
    
    # Set timeouts
    http.open_timeout = 10
    http.read_timeout = 30
    
    if uri.scheme == 'https'
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_NONE
    end
    
    http
  end
  
  # Retrieve certificate from Vault KV engine (for external certificates)
  def retrieve_from_kv_engine(new_resource)
    require 'json'
    require 'base64'
    
    # Build KV v2 API path: /v1/{mount}/data/{path}
    kv_path = "/v1/#{new_resource.kv_mount_path}/data/#{new_resource.kv_secret_path}"
    full_uri = "#{new_resource.pki_server_uri}#{kv_path}"
    
    begin
      http = create_http_client(new_resource.pki_server_uri)
      uri = URI.parse(full_uri)
      
      request = Net::HTTP::Get.new(uri.request_uri)
      request['X-Vault-Token'] = new_resource.access_token
      request['Content-Type'] = 'application/json'
      
      response = http.request(request)
      Chef::Log.debug("Vault KV request URI: #{full_uri}}")
      
      unless response.code == '200'
        raise "Failed to retrieve certificate from Vault KV: #{response.code} - #{response.body}"
      end
      
      data = JSON.parse(response.body)
      cert_data = data['data']['data']
      
      # Validate required fields exist (using actual Vault field names)
      unless cert_data['cert'] && cert_data['privkey']
        Chef::Log.error("Available keys: #{cert_data.keys.inspect}")
        raise "Missing required certificate fields. Expected 'cert' and 'privkey' in Vault KV secret"
      end
      
      # Certificate goes to cert file (just the leaf cert)
      # Fullchain/chain goes to CA file (chain without leaf, or fullchain - we'll use fullchain as primary)
      {
        'certificate' => cert_data['fullchain'] ? Base64.decode64(cert_data['fullchain']) : Base64.decode64(cert_data['cert']),
        'private_key' => Base64.decode64(cert_data['privkey']),
        'issuing_ca' => cert_data['chain'] ? Base64.decode64(cert_data['chain']) : nil
      }
    rescue Net::OpenTimeout => e
      Chef::Log.error("Network timeout connecting to Vault: #{new_resource.pki_server_uri}")
      raise
    rescue => e
      Chef::Log.error("Error retrieving certificate from Vault: #{e.class} - #{e.message}")
      raise
    end
  end
  
  # Generate certificate from Vault PKI engine (for subdomain and mtls)
  def generate_from_pki_engine(new_resource)
    require 'json'
    
    # Determine role based on certificate type
    role = new_resource.certificate_type == 'subdomain' ? 'subdomain-role' : 'mtls-role'
    
    # Build PKI API path: /v1/{mount}/issue/{role}
    pki_path = "/v1/#{new_resource.pki_mount_path}/issue/#{role}"
    full_uri = "#{new_resource.pki_server_uri}#{pki_path}"
    
    http = create_http_client(new_resource.pki_server_uri)
    uri = URI.parse(full_uri)
    
    # Build request body
    request_body = {}
    
    # Add common_name unless disabled
    unless new_resource.disable_common_name
      request_body['common_name'] = new_resource.fqdn
    end
    
    # Add alt_names if provided (comma-separated string)
    if new_resource.alt_names && !new_resource.alt_names.empty?
      request_body['alt_names'] = new_resource.alt_names.join(',')
    end
    
    # Add ip_sans if provided (comma-separated string)
    if new_resource.ip_sans && !new_resource.ip_sans.empty?
      request_body['ip_sans'] = new_resource.ip_sans.join(',')
    end
    
    # Add TTL if specified
    if new_resource.ttl
      request_body['ttl'] = new_resource.ttl
    end
    
    request = Net::HTTP::Post.new(uri.request_uri)
    request['X-Vault-Token'] = new_resource.access_token
    request['Content-Type'] = 'application/json'
    request.body = request_body.to_json
    
    Chef::Log.info("Generating certificate from Vault PKI: #{pki_path}")
    Chef::Log.debug("Request body: #{request_body.inspect}")
    
    response = http.request(request)
    
    unless response.code == '200'
      raise "Failed to generate certificate from Vault PKI: #{response.code} - #{response.body}"
    end
    
    data = JSON.parse(response.body)
    
    # PKI response structure: response.data.{certificate, private_key, issuing_ca}
    cert_data = data['data']
    Chef::Log.debug("Received certificate data keys: #{data}")
    
    # Fetch root CA from root PKI mount to build full chain
    intermediate_ca = cert_data['issuing_ca']
    root_ca = fetch_root_ca(new_resource)
    
    # Build full CA chain: intermediate + root
    full_ca_chain = if root_ca
      "#{intermediate_ca}\n#{root_ca}"
    else
      intermediate_ca
    end
    
    {
      'certificate' => cert_data['certificate'],
      'private_key' => cert_data['private_key'],
      'issuing_ca' => full_ca_chain
    }
  end
  
  # Fetch root CA certificate from Vault PKI root mount
  def fetch_root_ca(new_resource)
    require 'net/http'
    require 'uri'
    
    # Build path to root CA: /v1/{root_mount}/ca/pem
    root_ca_path = "/v1/#{new_resource.root_pki_mount_path}/ca/pem"
    full_uri = "#{new_resource.pki_server_uri}#{root_ca_path}"
    
    begin
      http = create_http_client(new_resource.pki_server_uri)
      uri = URI.parse(full_uri)
      
      request = Net::HTTP::Get.new(uri.request_uri)
      request['X-Vault-Token'] = new_resource.access_token
      
      Chef::Log.info("Fetching root CA from Vault: #{root_ca_path}")
      response = http.request(request)
      
      unless response.code == '200'
        Chef::Log.warn("Failed to retrieve root CA from Vault: #{response.code} - #{response.body}")
        return nil
      end
      
      root_ca_cert = response.body.strip
      Chef::Log.info("Successfully retrieved root CA certificate")
      root_ca_cert
      
    rescue => e
      Chef::Log.warn("Error fetching root CA from Vault (will use intermediate only): #{e.message}")
      nil
    end
  end
end

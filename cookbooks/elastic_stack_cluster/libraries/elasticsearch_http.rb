# Helper module for making HTTP requests to Elasticsearch
module ElasticsearchHTTP
  # Create an HTTP client configured for Elasticsearch
  def self.create_client(node, hostname: nil, port: nil)
    require 'net/http'
    require 'uri'
    require 'openssl'
    
    http_ssl_enabled = node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true'
    domain = node['metadata']['elastic_stack_cluster']['domain']
    node_number = node['metadata']['elastic_stack_cluster']['node_number']
    
    port ||= node['elastic_stack_cluster']['port']
    
    # Use DNS hostname for SSL certificate validation
    if hostname.nil?
      hostname = http_ssl_enabled ? "es#{node_number}.#{domain}" : node['ipaddress']
    end
    
    http = Net::HTTP.new(hostname, port)
    
    if http_ssl_enabled
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_NONE  # For self-signed certificates
    end
    
    {
      http: http,
      protocol: http_ssl_enabled ? 'https' : 'http',
      hostname: hostname,
      port: port
    }
  end
  
  # Make a request to Elasticsearch with authentication
  def self.request(client, method, path, username, password, body: nil)
    require 'json'
    require 'base64'
    
    request = case method
              when :get then Net::HTTP::Get.new(path, { 'Content-Type' => 'application/json' })
              when :post then Net::HTTP::Post.new(path, { 'Content-Type' => 'application/json' })
              when :put then Net::HTTP::Put.new(path, { 'Content-Type' => 'application/json' })
              when :delete then Net::HTTP::Delete.new(path, { 'Content-Type' => 'application/json' })
              end
    
    request.basic_auth(username, password) if username && password
    request.body = body.to_json if body
    
    client[:http].request(request)
  end
  
  # Build full URL for elasticsearch-reset-password command
  def self.build_url(node)
    http_ssl_enabled = node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true'
    domain = node['metadata']['elastic_stack_cluster']['domain']
    node_number = node['metadata']['elastic_stack_cluster']['node_number']
    port = node['elastic_stack_cluster']['port']
    
    protocol = http_ssl_enabled ? 'https' : 'http'
    hostname = "es#{node_number}.#{domain}"
    
    "#{protocol}://#{hostname}:#{port}"
  end
end

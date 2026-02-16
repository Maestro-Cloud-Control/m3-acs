require 'net/http'
require 'digest'

module Eporch2
  module Helpers
    def http_get(url:, params: {}, limit: 2, attempts: 5, delay: 10)
      raise ArgumentError, 'HTTP redirect too deep' if limit == 0
      Chef::Log.debug("Trying to download from #{url}")
      uri = URI(url)
      params.empty? || (uri.query = URI.encode_www_form(params))
      http = Net::HTTP.new(uri.host, uri.port)
      http.open_timeout = 5
      http.read_timeout = 5
      res = Net::HTTP.get_response(uri)
      Chef::Log.debug("#{res.message} #{res.code}")
      case res
      when Net::HTTPSuccess
        return res.body
      when Net::HTTPRedirection
        location = res['location']
        Chef::Log.debug("Received redirect to #{location}")
        return http_get(url: location, limit: limit - 1)
      else
        Chef::Log.warn("Unable to get from #{url} with parameters: #{params}.\nServer returned #{res.code}")
        raise IOError, 'Max retries exceeded' if attempts <= 1
        Chef::Log.debug("Sleeping for #{delay} sec")
        sleep(delay)
        Chef::Log.info('Retying...')
        return http_get(url: url, params: params, attempts: attempts - 1)
      end
    end

    def validate_string(string, sha256)
      (Digest::SHA256.hexdigest string) == sha256
    end

    def gpg_decrypt(message)
      environment = platform_family?('windows') ? nil : { GNUPGHOME: node['gpg']['home'] }
      shell = Mixlib::ShellOut.new("#{node['gpg']['gpg_binary']} -d -u #{node['gpg']['eporchsec']['name']}", input: message, environment: environment)
      shell.run_command
      shell.error! || shell.stdout
    end
    
    # Search for and retrieve Vault PKI service details
    # Returns hash with :token and :url keys, or raises error if not found
    def find_vault_pki_service(vault_service_name, max_tries: 30, sleep_interval: 10)
      require 'chef/search/query'
      query = Chef::Search::Query.new
      tries = 0
      
      Chef::Log.info("Searching for Vault PKI service: #{vault_service_name}")
      
      until tries >= max_tries
        search_result = query.search(:node, "vault_pki_vault_service_name:#{vault_service_name}")
        
        unless search_result.first.empty?
          search_result.first.each do |found_node|
            if found_node['vault_pki'] && found_node['vault_pki']['token'] && found_node['vault_pki']['url']
              Chef::Log.info("Found Vault PKI node")
              return {
                token: found_node['vault_pki']['token'],
                url: found_node['vault_pki']['url']
              }
            end
          end
        end
        
        Chef::Log.info("Waiting for Vault PKI service... (#{tries + 1}/#{max_tries})")
        sleep sleep_interval
        tries += 1
      end
      
      raise "Failed to find Vault PKI service: #{vault_service_name}"
    end
  end
end

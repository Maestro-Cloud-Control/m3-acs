configure_ssl = node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true'
unique_id = node['metadata']['elastic_stack_cluster']['unique_id']
use_pki_cert = node['metadata']['elastic_stack_cluster']['use_pki_cert'] == 'true'
if node['metadata']['elastic_stack_cluster']['internal_dns'] && !node['metadata']['elastic_stack_cluster']['internal_dns'].empty?
  node.override['metadata']['elastic_stack_cluster']['kibana_domain'] = node['metadata']['elastic_stack_cluster']['domain']
  node.override['metadata']['elastic_stack_cluster']['domain'] = node['metadata']['elastic_stack_cluster']['internal_dns']
end
domain = node['metadata']['elastic_stack_cluster']['domain']
kibana_domain = node['metadata']['elastic_stack_cluster']['kibana_domain']
vault_service_name = node['metadata']['elastic_stack_cluster']['vault_service_name']

# Remove previous elastic_stack_cluster entries from /etc/hosts
execute 'Remove domain entries from hosts' do
  command "sed -i '/\\.#{domain}$/d' /etc/hosts"
  action :run
end

ruby_block 'Wait for all Elastic stack cluster nodes' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    tries = 0
    all_nodes = []
    until all_nodes.size >= 4 || tries >= 60  # Wait for at least 4 nodes
      search_result = query.search(:node, "metadata_elastic_stack_cluster_unique_id:#{unique_id} OR metadata_elastic_stack_cluster_unique_id:#{unique_id}")
      all_nodes = search_result.first
      Chef::Log.info("Waiting for all Elastic nodes... found #{all_nodes.size}/4")
      sleep 10
      tries += 1
    end

    # Build hosts entries
    hosts_entries = []
    elasticsearch_urls = []
    all_nodes.each do |cluster_node|
      node_number = cluster_node['metadata']['elastic_stack_cluster']['node_number']
      node_ip = cluster_node['ipaddress']
      node_type = cluster_node['metadata']['elastic_stack_cluster']['node_type']
      
      if node_type == 'elasticsearch'
        hosts_entries << "#{node_ip} es#{node_number}.#{domain}"
        protocol = configure_ssl ? 'https' : 'http'
        elasticsearch_urls << "#{protocol}://es#{node_number}.#{domain}:9200"
      elsif node_type == 'kibana'
        hosts_entries << "#{node_ip} kibana.#{domain}"
      end
    end
    node.run_state['hosts_entries'] = hosts_entries.join("\n")
    node.run_state['elasticsearch_urls'] = elasticsearch_urls
  end
end

# Update /etc/hosts with cluster nodes
execute 'Add Elastic cluster hosts entries' do
  command lazy { "echo '#{node.run_state['hosts_entries']}' >> /etc/hosts" }
end

# Install Kibana
package 'kibana' do
  version node['elastic_stack_cluster']['components_version']
  action :install
end

if configure_ssl && use_pki_cert
  directory node['elastic_stack_cluster']['kibana_certs_dir'] + "/elastic" do 
    owner 'kibana'
    group 'kibana'
    mode '0755'
    action :create
    recursive true
  end

  # Retrieve Vault PKI service details
  ruby_block 'Retrieve Vault PKI credentials' do
    block do
      extend Eporch2::Helpers
      vault_details = find_vault_pki_service(vault_service_name)
      node.run_state['vault_pki_token'] = vault_details[:token]
      node.run_state['vault_pki_url'] = vault_details[:url]
      Chef::Log.info("Using Vault PKI server at #{vault_details[:url]}")
    end
    action :run
  end

  vault_certificates "kibana.#{domain}" do
    certificate_type 'subdomain'
    pki_server_uri lazy { node.run_state['vault_pki_url'] }
    access_token lazy { node.run_state['vault_pki_token'] }
    fqdn "kibana.#{domain}"
    alt_names ["kibana.#{domain}"]
    output_dir "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic"
    cert_filename 'elastic-stack.crt'
    key_filename 'elastic-stack.key'
    ca_filename 'elastic-stack-ca.crt'
    owner 'kibana'
    group 'kibana'
    mode '0600'
    action :create
  end

  # Retrieve Bareos Let's Encrypt certificate from Vault KV
  vault_certificates "kibana.#{kibana_domain}" do
    certificate_type 'letsencrypt'
    pki_server_uri lazy { node.run_state['vault_pki_url'] }
    access_token lazy { node.run_state['vault_pki_token'] }
    kv_secret_path "*.#{kibana_domain}"
    output_dir "#{node['elastic_stack_cluster']['kibana_certs_dir']}"
    cert_filename 'elastic-stack.crt'
    key_filename 'elastic-stack.key'
    ca_filename 'elastic-stack-ca.crt'
    owner 'kibana'
    group 'kibana'
    mode '0600'
    action :create
  end

  # Create fullchain file
  file "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.fullchain.crt" do
    content lazy {
      cert = ::File.read("#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.crt")
      ca = ::File.read("#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack-ca.crt")
      "#{cert}\n#{ca}"
    }
    owner 'kibana'
    group 'kibana'
    mode '0644'
    action :create
  end
end

# SSL configuration if enabled
if configure_ssl && !use_pki_cert
  # Create Kibana certs directory (after kibana package is installed)
  directory node['elastic_stack_cluster']['kibana_certs_dir'] do 
    owner 'root'  # Use root initially, will change ownership later
    group 'root'
    mode '0755'
    action :create
    recursive true
  end

  # Fetch certificates from ES leader node
  ruby_block 'fetch elasticsearch certs from leader for kibana' do
    block do
      require 'chef/search/query'
      query = Chef::Search::Query.new
      tries = 0
      certs_node = nil
      until certs_node || tries >= 30
        Chef::Log.info "Waiting for certificates to be ready..."
        sleep 10
        tries += 1
        result = query.search(:node, "metadata_elastic_stack_cluster_unique_id:#{unique_id} AND metadata_elastic_stack_cluster_is_first_node:true")
        leader = result.first.first
        if leader && leader['shared'] && leader['shared']['certs_ready'] == 'true'
          certs_node = leader
        end
      end
      raise 'Could not fetch certificates from leader' unless certs_node
      node.run_state['certs_node'] = certs_node
      Chef::Log.info "Certificates are ready for Kibana"
    end
  end

  file "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack-ca.crt" do
    content lazy { node.run_state['certs_node']['shared']['ca'] }
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end

  file "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.fullchain.crt" do
    content lazy { node.run_state['certs_node']['shared']['fullchain'] }
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end

  file "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.key" do
    content lazy { node.run_state['certs_node']['shared']['private_key'] }
    owner 'root'
    group 'root'
    mode '0600'
    action :create
  end

  # Set proper ownership for Kibana certificates after kibana service is installed
  bash 'Set kibana certs ownership' do
    user 'root'
    code <<-EOH
      # Ensure kibana user exists (should be created by package installation)
      if id -u kibana >/dev/null 2>&1; then
        chown -R kibana:kibana #{node['elastic_stack_cluster']['kibana_certs_dir']}
        chmod 700 #{node['elastic_stack_cluster']['kibana_certs_dir']}
        chmod 600 #{node['elastic_stack_cluster']['kibana_certs_dir']}/*.key
        chmod 644 #{node['elastic_stack_cluster']['kibana_certs_dir']}/*.crt
      else
        echo "Warning: kibana user not found, keeping root ownership"
      fi
    EOH
  end
end

# Configure nginx for HTTP to HTTPS redirect
if configure_ssl
  # Install nginx
  package 'nginx' do
    action :install
  end

  # Create sites-available and sites-enabled directories (for RHEL compatibility)
 

  if node['platform_family'] == 'rhel'
    # Replace nginx.conf to remove default server block
    template '/etc/nginx/nginx.conf' do
      source 'nginx.conf.erb'
      owner 'root'
      group 'root'
      mode '0644'
      notifies :reload, 'service[nginx]', :delayed
    end

    # Remove default nginx configuration file if it exists
    file '/etc/nginx/conf.d/default.conf' do
      action :delete
      notifies :reload, 'service[nginx]', :delayed
    end

    template '/etc/nginx/conf.d/kibana-proxy.conf' do
      source 'nginx-kibana-proxy.conf.erb'
      owner 'root'
      group 'root'
      mode '0644'
      variables(
        ssl_certificate: "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.fullchain.crt",
        ssl_key: "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.key"
      )
      notifies :reload, 'service[nginx]', :delayed
    end

  else 
    directory '/etc/nginx/sites-available' do
      owner 'root'
      group 'root'
      mode '0755'
      action :create
      recursive true
    end

    directory '/etc/nginx/sites-enabled' do
      owner 'root'
      group 'root'
      mode '0755'
      action :create
      recursive true
    end

      # Configure nginx as SSL reverse proxy to Kibana
    template '/etc/nginx/sites-available/kibana-proxy' do
      source 'nginx-kibana-proxy.conf.erb'
      owner 'root'
      group 'root'
      mode '0644'
      variables(
        ssl_certificate: "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.fullchain.crt",
        ssl_key: "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.key"
      )
      notifies :reload, 'service[nginx]', :delayed
    end

    link '/etc/nginx/sites-enabled/kibana-proxy' do
      to '/etc/nginx/sites-available/kibana-proxy'
      action :create
      notifies :reload, 'service[nginx]', :delayed
    end

    # Remove default nginx site that conflicts with default_server
    file '/etc/nginx/sites-enabled/default' do
      action :delete
      notifies :reload, 'service[nginx]', :delayed
    end
  end
  
  service 'nginx' do
    action [:enable, :start]
  end
end

# Create Kibana log directory
directory '/var/log/kibana' do
  owner 'kibana'
  group 'kibana'
  mode '0755'
  action :create
end

# Retrieve kibana_admin password from the first Elasticsearch node
ruby_block 'retrieve_kibana_admin_password' do
  block do
    # Search for the first ES node that has the kibana_admin password
    es_nodes = search(:node, 'metadata_elastic_stack_cluster_is_first_node:true')
    
    if es_nodes && !es_nodes.empty?
      first_es_node = es_nodes.first
      
      # Try to get password from node attributes (saved by ES node)
      if first_es_node['elastic_stack_cluster'] && first_es_node['elastic_stack_cluster']['kibana_admin_password']
        node.run_state['kibana_admin_password'] = first_es_node['elastic_stack_cluster']['kibana_admin_password']
        Chef::Log.info("Retrieved kibana_admin password from ES node: #{first_es_node.name}")
      else
        # Fallback to metadata if not yet saved in node attributes
        if node['metadata']['elastic_stack_cluster']['kibana_admin_password']
          node.run_state['kibana_admin_password'] = node['metadata']['elastic_stack_cluster']['kibana_admin_password']
          Chef::Log.info("Using kibana_admin password from metadata")
        else
          raise "Cannot find kibana_admin password in ES node attributes or metadata"
        end
      end
    else
      # If ES node not found yet, use metadata directly
      if node['metadata']['elastic_stack_cluster']['kibana_admin_password']
        node.run_state['kibana_admin_password'] = node['metadata']['elastic_stack_cluster']['kibana_admin_password']
        Chef::Log.info("Using kibana_admin password from metadata (ES node not found in search)")
      else
        raise "Cannot find kibana_admin password - ES node not found and no metadata available"
      end
    end
  end
  action :run
end

# Configure Kibana to connect to Elasticsearch
template '/etc/kibana/kibana.yml' do
  source 'kibana.yml.erb'
  owner 'root'
  group 'root'
  mode '0644'
  sensitive true
  variables(
    port: 5601,
    server_host: 'localhost',
    elasticsearch_hosts: lazy { node.run_state['elasticsearch_urls'] },
    configure_ssl: configure_ssl,
    ca_cert_path: configure_ssl ? "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack-ca.crt" : nil,
    server_ssl_enabled: false,
    server_ssl_certificate: nil,
    server_ssl_key: nil,
    kibana_admin_password: lazy { node.run_state['kibana_admin_password'] }
  )
  notifies :restart, 'service[kibana]', :immediately
end

service 'kibana' do
  action [:enable, :start]
end

# Open firewall ports on RHEL
if node['platform_family'] == 'rhel'
  if configure_ssl
    execute 'Open Kibana ports in firewall' do
      command <<-EOF
      firewall-cmd --permanent --add-port=80/tcp
      firewall-cmd --permanent --add-port=443/tcp
      firewall-cmd --reload
      EOF
      action :run
      only_if { `systemctl is-active firewalld`.chomp == 'active' }
    end

    execute 'Add SELinux port exception for Kibana' do
      command "semanage port -a -t http_port_t -p tcp 443 || semanage port -m -t http_port_t -p tcp 443"
      action :run
      only_if { `getenforce`.chomp != 'Disabled' }
    end
  else
    execute 'Open Kibana port in firewall' do
      command <<-EOF
      firewall-cmd --permanent --add-port=5601/tcp
      firewall-cmd --reload
      EOF
      action :run
      only_if { `systemctl is-active firewalld`.chomp == 'active' }
    end
  end
end

# Wait for Kibana to be ready
ruby_block 'wait_for_kibana' do
  block do
    require 'net/http'
    require 'uri'

    uri = URI.parse("http://localhost:5601/api/status")
    http = Net::HTTP.new(uri.host, uri.port)

    30.times do |attempt|
      begin
        response = http.get(uri.path)
        if [200, 401].include?(response.code.to_i)
          Chef::Log.info("Kibana is ready after #{attempt + 1} attempts")
          break
        end
      rescue => e
        Chef::Log.debug("Waiting for Kibana: #{e.message}")
      end
      sleep 10
    end
  end
end

# Import dashboards from files/dashboards
Dir.glob("#{Chef::Config[:file_cache_path]}/cookbooks/elastic_stack_cluster/files/dashboards/*.ndjson").each do |dashboard_file|
  dashboard_name = File.basename(dashboard_file, '.ndjson')
  
  cookbook_file "/tmp/#{dashboard_name}.ndjson" do
    source "dashboards/#{dashboard_name}.ndjson"
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end
  
  execute "import_dashboard_#{dashboard_name}" do
    command lazy {
      <<-EOH
      curl -X POST "http://localhost:5601/api/saved_objects/_import?overwrite=true" \
        -H "kbn-xsrf: true" \
        -u "kibana_admin:#{node.run_state['kibana_admin_password']}" \
        --form file=@/tmp/#{dashboard_name}.ndjson
    EOH
    }
    live_stream true
    not_if { ::File.exist?("/var/lib/kibana/.dashboard_#{dashboard_name}_imported") }
    notifies :create, "file[/var/lib/kibana/.dashboard_#{dashboard_name}_imported]", :immediately
  end
  
  file "/var/lib/kibana/.dashboard_#{dashboard_name}_imported" do
    content "Imported at #{Time.now}"
    owner 'kibana'
    group 'kibana'
    mode '0644'
    action :nothing
  end
end

# Install Beats agents on Kibana node for setup
# Retrieve beats_setup credentials from first Elasticsearch node
ruby_block 'retrieve_beats_setup_credentials' do
  block do
    require 'chef/search/query'
    query = Chef::Search::Query.new
    unique_id = node['metadata']['elastic_stack_cluster']['unique_id']
    tries = 0
    credentials_retrieved = false
    
    until credentials_retrieved || tries >= 30
      Chef::Log.info "Waiting for beats_setup credentials to be available..."
      sleep 10
      tries += 1
      
      result = query.search(:node, "metadata_elastic_stack_cluster_unique_id:#{unique_id} AND metadata_elastic_stack_cluster_is_first_node:true")
      first_node = result.first.first rescue nil
      
      if first_node && first_node['elastic_stack_cluster']
        if first_node['elastic_stack_cluster']['beats_setup_password'] && first_node['elastic_stack_cluster']['beats_password']
          node.run_state['beats_setup_password'] = first_node['elastic_stack_cluster']['beats_setup_password']
          node.run_state['beats_writer_password'] = first_node['elastic_stack_cluster']['beats_password']
          credentials_retrieved = true
          Chef::Log.info "Retrieved beats_setup and beats_writer credentials from first node"
        end
      end
    end
    
    raise 'Failed to retrieve beats credentials from first node' unless credentials_retrieved
  end
end

# Install Filebeat
package 'filebeat' do
  version node['elastic_stack_cluster']['components_version']
  action :install
end

# Install Metricbeat
package 'metricbeat' do
  version node['elastic_stack_cluster']['components_version']
  action :install
end

# Install Heartbeat
package 'heartbeat-elastic' do
  version node['elastic_stack_cluster']['components_version']
  action :install
end

# Create minimal Heartbeat config for setup
file '/etc/heartbeat/heartbeat.yml' do
  content <<-EOH
heartbeat.monitors:
- type: http
  schedule: '@every 10s'
  urls: ["http://localhost:5601"]
  EOH
  owner 'root'
  group 'root'
  mode '0644'
  action :create
  not_if { ::File.exist?('/etc/heartbeat/heartbeat.yml') }
end

# Install Auditbeat
package 'auditbeat' do
  version node['elastic_stack_cluster']['components_version']
  action :install
end

# Create minimal Auditbeat config for setup
file '/etc/auditbeat/auditbeat.yml' do
  content <<-EOH
auditbeat.modules:
- module: file_integrity
  paths:
  - /bin
  - /usr/bin
  - /sbin
  - /usr/sbin
  EOH
  owner 'root'
  group 'root'
  mode '0644'
  action :create
  not_if { ::File.exist?('/etc/auditbeat/auditbeat.yml') }
end

# Setup Filebeat using beats_setup user
execute 'filebeat_setup' do
  command lazy {
    es_url = node.run_state['elasticsearch_urls'].first
    setup_password = node.run_state['beats_setup_password']
    
    Chef::Log.info("Filebeat setup: ES URL=#{es_url}, SSL=#{configure_ssl}")
    
    <<-EOH
    set -e
    filebeat setup \
      -E output.elasticsearch.hosts=["#{es_url}"] \
      -E output.elasticsearch.username=beats_setup \
      -E output.elasticsearch.password='#{setup_password}' \
      #{configure_ssl ? "-E output.elasticsearch.ssl.certificate_authorities=[\"#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack-ca.crt\"]" : ""} \
      #{configure_ssl ? "-E output.elasticsearch.ssl.verification_mode=certificate" : ""} \
      -E setup.kibana.host="http://localhost:5601"
    EOH
  }
  sensitive false
  live_stream true
  not_if { ::File.exist?('/var/lib/kibana/.filebeat_setup_done') }
  notifies :create, 'file[/var/lib/kibana/.filebeat_setup_done]', :immediately
end

file '/var/lib/kibana/.filebeat_setup_done' do
  content "Setup completed at #{Time.now}"
  owner 'root'
  group 'root'
  mode '0644'
  action :nothing
end

# Setup Metricbeat using beats_setup user
execute 'metricbeat_setup' do
  command lazy {
    es_url = node.run_state['elasticsearch_urls'].first
    setup_password = node.run_state['beats_setup_password']
    
    Chef::Log.info("Metricbeat setup: ES URL=#{es_url}, SSL=#{configure_ssl}")
    
    <<-EOH
    set -e
    metricbeat setup \
      -E output.elasticsearch.hosts=["#{es_url}"] \
      -E output.elasticsearch.username=beats_setup \
      -E output.elasticsearch.password='#{setup_password}' \
      #{configure_ssl ? "-E output.elasticsearch.ssl.certificate_authorities=[\"#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack-ca.crt\"]" : ""} \
      #{configure_ssl ? "-E output.elasticsearch.ssl.verification_mode=certificate" : ""} \
      -E setup.kibana.host="http://localhost:5601"
    EOH
  }
  sensitive false
  live_stream true
  not_if { ::File.exist?('/var/lib/kibana/.metricbeat_setup_done') }
  notifies :create, 'file[/var/lib/kibana/.metricbeat_setup_done]', :immediately
end

file '/var/lib/kibana/.metricbeat_setup_done' do
  content "Setup completed at #{Time.now}"
  owner 'root'
  group 'root'
  mode '0644'
  action :nothing
end

# Setup Heartbeat using beats_setup user
execute 'heartbeat_setup' do
  command lazy {
    es_url = node.run_state['elasticsearch_urls'].first
    setup_password = node.run_state['beats_setup_password']
    
    Chef::Log.info("Heartbeat setup: ES URL=#{es_url}, SSL=#{configure_ssl}")
    
    <<-EOH
    set -e
    heartbeat setup \
      -E output.elasticsearch.hosts=["#{es_url}"] \
      -E output.elasticsearch.username=beats_setup \
      -E output.elasticsearch.password='#{setup_password}' \
      #{configure_ssl ? "-E output.elasticsearch.ssl.certificate_authorities=[\"#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack-ca.crt\"]" : ""} \
      #{configure_ssl ? "-E output.elasticsearch.ssl.verification_mode=certificate" : ""} \
      -E setup.kibana.host="http://localhost:5601"
    EOH
  }
  sensitive false
  live_stream true
  not_if { ::File.exist?('/var/lib/kibana/.heartbeat_setup_done') }
  notifies :create, 'file[/var/lib/kibana/.heartbeat_setup_done]', :immediately
end

file '/var/lib/kibana/.heartbeat_setup_done' do
  content "Setup completed at #{Time.now}"
  owner 'root'
  group 'root'
  mode '0644'
  action :nothing
end

# Setup Auditbeat using beats_setup user
execute 'auditbeat_setup' do
  command lazy {
    es_url = node.run_state['elasticsearch_urls'].first
    setup_password = node.run_state['beats_setup_password']
    
    Chef::Log.info("Auditbeat setup: ES URL=#{es_url}, SSL=#{configure_ssl}")
    
    <<-EOH
    set -e
    auditbeat setup \
      -E output.elasticsearch.hosts=["#{es_url}"] \
      -E output.elasticsearch.username=beats_setup \
      -E output.elasticsearch.password='#{setup_password}' \
      #{configure_ssl ? "-E output.elasticsearch.ssl.certificate_authorities=[\"#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack-ca.crt\"]" : ""} \
      #{configure_ssl ? "-E output.elasticsearch.ssl.verification_mode=certificate" : ""} \
      -E setup.kibana.host="http://localhost:5601"
    EOH
  }
  sensitive false
  live_stream true
  not_if { ::File.exist?('/var/lib/kibana/.auditbeat_setup_done') }
  notifies :create, 'file[/var/lib/kibana/.auditbeat_setup_done]', :immediately
end

file '/var/lib/kibana/.auditbeat_setup_done' do
  content "Setup completed at #{Time.now}"
  owner 'root'
  group 'root'
  mode '0644'
  action :nothing
end

Chef::Log.info "All beats agents installed and setup completed on Kibana node"

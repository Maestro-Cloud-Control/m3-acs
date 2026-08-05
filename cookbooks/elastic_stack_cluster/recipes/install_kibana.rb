configure_ssl = node['metadata']['elastic_stack_cluster']['configure_ssl'] == 'true'
configure_as_monitoring_service = node['metadata']['elastic_stack_cluster']['configure_as_monitoring_service'] == 'true'
enable_self_monitoring = node['metadata']['elastic_stack_cluster']['enable_self_monitoring'] == 'true'
unique_id = node['metadata']['elastic_stack_cluster']['unique_id']
node_id = node['metadata']['elastic_stack_cluster']['node_id']
if node['metadata']['elastic_stack_cluster']['internal_dns'] && !node['metadata']['elastic_stack_cluster']['internal_dns'].empty?
  node.override['metadata']['elastic_stack_cluster']['kibana_domain'] = node['metadata']['elastic_stack_cluster']['domain']
  node.override['metadata']['elastic_stack_cluster']['domain'] = node['metadata']['elastic_stack_cluster']['internal_dns']
end
hostname = node['metadata']['elastic_stack_cluster']['hostname']
domain = node['metadata']['elastic_stack_cluster']['domain']
kibana_domain = node['metadata']['elastic_stack_cluster']['kibana_domain']
use_pki_cert = node['metadata']['elastic_stack_cluster']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['elastic_stack_cluster']['vault_service_name']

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

  vault_certificates "#{hostname}.#{domain}" do
    certificate_type 'subdomain'
    pki_server_uri lazy { node.run_state['vault_pki_url'] }
    access_token lazy { node.run_state['vault_pki_token'] }
    fqdn "#{hostname}.#{domain}"
    alt_names ["#{hostname}.#{domain}"]
    output_dir "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic"
    cert_filename 'elastic-stack.crt'
    key_filename 'elastic-stack.key'
    ca_filename 'elastic-stack-ca.crt'
    owner 'kibana'
    group 'kibana'
    mode '0600'
    action :create
  end

  # Retrieve Kibana Let's Encrypt certificate from Vault KV
  vault_certificates "*.#{kibana_domain}" do
    certificate_type 'external'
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
  directory node['elastic_stack_cluster']['kibana_certs_dir'] + '/elastic' do 
    owner 'root'  # Use root initially, will change ownership later
    group 'root'
    mode '0755'
    action :create
    recursive true
  end

  ssl_certs 'elastic_stack_cluster_ca' do
    ca_name 'ElasticStack Cluster Root CA'
    output_dir node['elastic_stack_cluster']['kibana_certs_dir'] + '/elastic'
    cluster true
    node_id node_id
    unique_id unique_id
    role_name 'elastic_stack_cluster'
    key_size 4096
    validity_days 3650
    organization 'ElasticStack Cluster'
    ca_cert_filename 'elastic-stack-ca.crt'
    ca_key_filename 'elastic-stack-ca.key'
    owner 'kibana'
    group 'kibana'
    action :create_ca
  end

  # All nodes generate their own certificates
  ssl_certs 'elastic_stack_cluster_cert' do
    output_dir node['elastic_stack_cluster']['kibana_certs_dir'] + '/elastic'
    common_name "#{hostname}.#{domain}"
    san_dns ["#{hostname}.#{domain}"]
    ca_cert_filename 'elastic-stack-ca.crt'
    ca_key_filename 'elastic-stack-ca.key'
    cert_filename 'elastic-stack.crt'
    key_filename 'elastic-stack.key'
    cert_validity_days 3650
    owner 'kibana'
    group 'kibana'
    action :generate_cert
  end

  # Create fullchain file
  file "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.fullchain.crt" do
    content lazy {
      cert = ::File.read("#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack.crt")
      ca = ::File.read("#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack-ca.crt")
      "#{cert}\n#{ca}"
    }
    owner 'kibana'
    group 'kibana'
    mode '0644'
    action :create
  end

  # Copy key and cert to parent certs dir so nginx can find them at the expected paths
  file "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.key" do
    content lazy { ::File.read("#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack.key") }
    owner 'kibana'
    group 'kibana'
    mode '0600'
    action :create
  end

  file "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic-stack.crt" do
    content lazy { ::File.read("#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack.crt") }
    owner 'kibana'
    group 'kibana'
    mode '0644'
    action :create
  end
end

# Create Kibana log directory
directory '/var/log/kibana' do
  owner 'kibana'
  group 'kibana'
  mode '0755'
  action :create
end

ruby_block 'get_es_hosts' do
  block do
    cluster_nodes = node.run_state['elastic_stack_cluster_nodes']
    es_nodes = cluster_nodes.select { |n| n['hostname'] =~ /\d+$/ }
    protocol = configure_ssl ? 'https' : 'http'
    connection_hosts = es_nodes.map { |n| "#{protocol}://#{n['fqdn']}:9200" }
    node.run_state['elasticsearch_hosts'] = connection_hosts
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
    public_base_url: "https://#{hostname}.#{kibana_domain}",
    elasticsearch_hosts: lazy { node.run_state['elasticsearch_hosts'] },
    configure_ssl: configure_ssl,
    ca_cert_path: configure_ssl ? "#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack-ca.crt" : nil,
    server_ssl_enabled: false,
    server_ssl_certificate: nil,
    server_ssl_key: nil,
    kibana_admin_password: node['metadata']['elastic_stack_cluster']['kibana_admin_password']
  )
  notifies :restart, 'service[kibana]', :immediately
end

service 'kibana' do
  action [:enable, :start]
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

if configure_as_monitoring_service
  # Setup Filebeat using beats_setup user
  execute 'filebeat_setup' do
    command lazy {
      es_url = node.run_state['elasticsearch_hosts'].first
      setup_password = node['metadata']['elastic_stack_cluster']['beats_setup_password']
      Chef::Log.info("Filebeat setup: ES URL=#{es_url}, SSL=#{configure_ssl}")
      
      <<-EOH
      set -e
      filebeat setup \
        -E output.elasticsearch.hosts=["#{es_url}"] \
        -E output.elasticsearch.username=beats_setup \
        -E output.elasticsearch.password='#{setup_password}' \
        #{configure_ssl ? "-E output.elasticsearch.ssl.certificate_authorities=[\"#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack-ca.crt\"]" : ""} \
        #{configure_ssl ? "-E output.elasticsearch.ssl.verification_mode=certificate" : ""} \
        -E setup.kibana.host="http://localhost:5601" \
        -E setup.kibana.username="kibana_admin" \
        -E setup.kibana.password="#{node['metadata']['elastic_stack_cluster']['kibana_admin_password']}"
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
      es_url = node.run_state['elasticsearch_hosts'].first
      setup_password = node['metadata']['elastic_stack_cluster']['beats_setup_password']
      
      Chef::Log.info("Metricbeat setup: ES URL=#{es_url}, SSL=#{configure_ssl}")
      
      <<-EOH
      set -e
      metricbeat setup \
        -E output.elasticsearch.hosts=["#{es_url}"] \
        -E output.elasticsearch.username=beats_setup \
        -E output.elasticsearch.password='#{setup_password}' \
        #{configure_ssl ? "-E output.elasticsearch.ssl.certificate_authorities=[\"#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack-ca.crt\"]" : ""} \
        #{configure_ssl ? "-E output.elasticsearch.ssl.verification_mode=certificate" : ""} \
        -E setup.kibana.host="http://localhost:5601" \
        -E setup.kibana.username="kibana_admin" \
        -E setup.kibana.password="#{node['metadata']['elastic_stack_cluster']['kibana_admin_password']}"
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
      es_url = node.run_state['elasticsearch_hosts'].first
      setup_password = node['metadata']['elastic_stack_cluster']['beats_setup_password']
      
      Chef::Log.info("Heartbeat setup: ES URL=#{es_url}, SSL=#{configure_ssl}")
      
      <<-EOH
      set -e
      heartbeat setup \
        -E output.elasticsearch.hosts=["#{es_url}"] \
        -E output.elasticsearch.username=beats_setup \
        -E output.elasticsearch.password='#{setup_password}' \
        #{configure_ssl ? "-E output.elasticsearch.ssl.certificate_authorities=[\"#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack-ca.crt\"]" : ""} \
        #{configure_ssl ? "-E output.elasticsearch.ssl.verification_mode=certificate" : ""} \
        -E setup.kibana.host="http://localhost:5601" \
        -E setup.kibana.username="kibana_admin" \
        -E setup.kibana.password="#{node['metadata']['elastic_stack_cluster']['kibana_admin_password']}"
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
      es_url = node.run_state['elasticsearch_hosts'].first
      setup_password = node['metadata']['elastic_stack_cluster']['beats_setup_password']
      
      Chef::Log.info("Auditbeat setup: ES URL=#{es_url}, SSL=#{configure_ssl}")
      
      <<-EOH
      set -e
      auditbeat setup \
        -E output.elasticsearch.hosts=["#{es_url}"] \
        -E output.elasticsearch.username=beats_setup \
        -E output.elasticsearch.password='#{setup_password}' \
        #{configure_ssl ? "-E output.elasticsearch.ssl.certificate_authorities=[\"#{node['elastic_stack_cluster']['kibana_certs_dir']}/elastic/elastic-stack-ca.crt\"]" : ""} \
        #{configure_ssl ? "-E output.elasticsearch.ssl.verification_mode=certificate" : ""} \
        -E setup.kibana.host="http://localhost:5601" \
        -E setup.kibana.username="kibana_admin" \
        -E setup.kibana.password="#{node['metadata']['elastic_stack_cluster']['kibana_admin_password']}"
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
end # configure_as_monitoring_service

Chef::Log.info "All beats agents installed and setup completed on Kibana node"

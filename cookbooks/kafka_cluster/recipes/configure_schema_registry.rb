#
# Cookbook:: kafka_cluster
# Recipe:: configure_schema_registry
#
# Copyright:: 2024, The Authors, All Rights Reserved.
#
# Configures Confluent Schema Registry for the Kafka cluster

uid = node['metadata']['kafka_node']['unique_id']
node_id = node['metadata']['kafka_node']['node_id']
keystore_password = node['metadata']['kafka_node']['keystore_password']
domain = node['metadata']['kafka_node']['domain']

domain_provided = domain != '-'

if domain_provided
  log "Using provided domain: #{domain}"
else
  log "Using default domain for Schema Registry: kafka<i>.#{uid}.local"
  domain = "#{uid}.local"
end

# Update keystore and truststore passwords from metadata if provided
if keystore_password && keystore_password != '-'
  node.override['schema_registry']['ssl_keystore_password'] = keystore_password
  node.override['schema_registry']['ssl_key_password'] = keystore_password
  node.override['schema_registry']['ssl_truststore_password'] = keystore_password
end

log "Configuring Schema Registry on node #{node_id}"

# Create Schema Registry directories
[
  node['schema_registry']['install_dir'],
  node['schema_registry']['config_dir'],
  node['schema_registry']['log_dir']
].each do |dir|
  directory dir do
    owner node['schema_registry']['user']
    group node['schema_registry']['group']
    mode '0755'
    recursive true
    action :create
  end
end

# Download and extract Confluent Schema Registry
remote_file "/tmp/#{node['schema_registry']['package_name']}.tar.gz" do
  source node['schema_registry']['download_url']
  mode '0644'
  action :create
  not_if { ::File.exist?("#{node['schema_registry']['install_dir']}/bin/schema-registry-start") }
end

bash 'extract_schema_registry' do
  user 'root'
  cwd '/tmp'
  code <<-EOH
    tar -xzf #{node['schema_registry']['package_name']}.tar.gz
    cp -r /tmp/confluent-#{node['schema_registry']['version']}/* #{node['schema_registry']['install_dir']}/
    chown -R #{node['schema_registry']['user']}:#{node['schema_registry']['group']} #{node['schema_registry']['install_dir']}
    rm -rf /tmp/confluent-#{node['schema_registry']['version']}
  EOH
  live_stream true
  not_if { ::File.exist?("#{node['schema_registry']['install_dir']}/bin/schema-registry-start") }
end

# Open firewall port for Schema Registry if firewalld is active
if node['platform_family'] == 'rhel'
  execute 'Open Schema Registry port in firewall' do
    command <<-EOF
      firewall-cmd --permanent --add-port=#{node['schema_registry']['port']}/tcp
      firewall-cmd --permanent --add-port=8082/tcp
      firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end

  execute 'Add SELinux port exceptions for Schema Registry' do
    command <<-EOF
    semanage port -a -t http_port_t -p tcp #{node['schema_registry']['port']} || semanage port -m -t http_port_t -p tcp #{node['schema_registry']['port']}
    semanage port -a -t http_port_t -p tcp 8082 || semanage port -m -t http_port_t -p tcp 8082
    EOF
    action :run
    only_if { `getenforce`.chomp != 'Disabled' }
  end
end

# Create Schema Registry configuration file
template "#{node['schema_registry']['config_dir']}/schema-registry.properties" do
  source 'schema-registry.properties.erb'
  owner node['schema_registry']['user']
  group node['schema_registry']['group']
  mode '0600'
  sensitive true
  action :create
  variables(
    node_id: node_id,
    domain: domain,
    protocol: 'https',
    port: 8081,
    bootstrap_servers: "kafka01.#{domain}:9092,kafka02.#{domain}:9092,kafka03.#{domain}:9092",
    kafka_store_topic: node['schema_registry']['kafka_store_topic'],
    kafka_store_replication_factor: node['schema_registry']['kafka_store_replication_factor'],
    schema_compatibility_level: node['schema_registry']['schema_compatibility_level'],
    leader_eligibility: node['schema_registry']['leader_eligibility'],
    ssl_keystore_location: node['schema_registry']['ssl_keystore_location'],
    ssl_keystore_password: node['schema_registry']['ssl_keystore_password'],
    ssl_key_password: node['schema_registry']['ssl_key_password'],
    ssl_truststore_location: node['schema_registry']['ssl_truststore_location'],
    ssl_truststore_password: node['schema_registry']['ssl_truststore_password']
  )
  notifies :restart, 'service[schema-registry]', :delayed
end

# Create log4j configuration for Schema Registry
template "#{node['schema_registry']['config_dir']}/schema-registry-log4j.properties" do
  source 'schema-registry-log4j.properties.erb'
  owner node['schema_registry']['user']
  group node['schema_registry']['group']
  mode '0644'
  action :create
  variables(
    log_dir: node['schema_registry']['log_dir']
  )
  notifies :restart, 'service[schema-registry]', :delayed
end

# Create systemd service file for Schema Registry
template '/etc/systemd/system/schema-registry.service' do
  source 'schema-registry.service.erb'
  owner 'root'
  group 'root'
  mode '0644'
  action :create
  variables(
    user: node['schema_registry']['user'],
    group: node['schema_registry']['group'],
    install_dir: node['schema_registry']['install_dir'],
    config_file: "#{node['schema_registry']['config_dir']}/schema-registry.properties",
    log4j_config: "#{node['schema_registry']['config_dir']}/schema-registry-log4j.properties",
    heap_opts: node['schema_registry']['heap_opts'],
    jmx_port: node['schema_registry']['jmx_port'],
    enable_jmx: node['schema_registry']['enable_jmx']
  )
  notifies :run, 'execute[systemd-reload-schema-registry]', :immediately
end

execute 'systemd-reload-schema-registry' do
  command 'systemctl daemon-reload'
  action :nothing
end

# Enable and start Schema Registry service
service 'schema-registry' do
  supports status: true, restart: true, reload: false
  action [:enable, :start]
end

# Wait for Schema Registry to be ready
ruby_block 'Wait for Schema Registry to be ready' do
  block do
    registry_ready = false
    retries = 0
    max_retries = 30
    
    until registry_ready || retries >= max_retries
      begin
        # Schema Registry always uses HTTPS on port 8082 (8081 + 1 in template)
        protocol = 'https'
        port = 8082
        hostname = "kafka0#{node_id}.#{domain}"
        
        # Full curl command with client certificates for mTLS
        cmd = "curl -s --cacert #{node['kafka']['dir']}/ssl/kafka-ca.crt " \
              "--cert #{node['kafka']['dir']}/ssl/kafka.fullchain.crt " \
              "--key #{node['kafka']['dir']}/ssl/kafka.key " \
              "--connect-timeout 5 --max-time 10 " \
              "-o /dev/null -w '%{http_code}' " \
              "#{protocol}://#{hostname}:#{port}/subjects"
        
        result = `#{cmd}`.strip
        
        # Check if the response is HTTP 200
        if result == '200'
          Chef::Log.info("Schema Registry is ready on #{hostname}:#{port}")
          registry_ready = true
        else
          Chef::Log.info("Schema Registry not ready yet, waiting... (#{retries + 1}/#{max_retries})")
          sleep 10
          retries += 1
        end
      rescue => e
        Chef::Log.info("Exception during health check (#{retries + 1}/#{max_retries}): #{e.message}")
        sleep 10
        retries += 1
      end
    end
    
    if !registry_ready
      Chef::Log.warn("Schema Registry did not respond after #{max_retries} retries, but continuing...")
    end
  end
end

log "Schema Registry configuration completed on node #{node_id}" do
  level :info
end

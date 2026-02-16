#
# Cookbook:: elastic_stack
# Recipe:: install_filebeat
#
# Copyright:: 2025, The Authors, All Rights Reserved.

package 'filebeat' do
  action :install
end

# Deploy main Filebeat configuration (normal operation)
template '/etc/filebeat/filebeat.yml' do
  source 'filebeat.yml.erb'
  owner 'root'
  group 'root'
  mode '0644'
  notifies :restart, 'service[filebeat]', :immediately
end

# Enable the system module
execute 'enable filebeat system module' do
  command 'filebeat modules enable system'
  not_if "filebeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w system"
end

# -----------------------------
# Setup phase (Elasticsearch only)
# -----------------------------
# Setup ingest pipelines (ignore logstash output)
execute 'setup filebeat pipelines' do
  command <<-EOH
    filebeat setup --pipelines --modules system \
      -E output.elasticsearch.hosts=["https://localhost:9200"] \
      -E output.elasticsearch.username=elastic \
      -E output.elasticsearch.password=#{node['metadata']['elastic_stack']['elastic_super_password']} \
      -E output.elasticsearch.ssl.certificate_authorities=["/etc/elasticsearch/certs/rootCA.crt"] \
      -E output.logstash.enabled=false
  EOH
  not_if "curl -s --cacert /etc/elasticsearch/certs/rootCA.crt -u elastic:#{node['metadata']['elastic_stack']['elastic_super_password']} https://localhost:9200/_ingest/pipeline | grep filebeat-#{node['elastic_stack']['components_version']}-system-syslog-pipeline"
end

# Load index templates (Elasticsearch only)
execute 'setup filebeat index template' do
  command <<-EOH
    filebeat setup --index-management \
      -E output.elasticsearch.hosts=["https://localhost:9200"] \
      -E output.elasticsearch.username=elastic \
      -E output.elasticsearch.password=#{node['metadata']['elastic_stack']['elastic_super_password']} \
      -E output.elasticsearch.ssl.certificate_authorities=["/etc/elasticsearch/certs/rootCA.crt"] \
      -E output.logstash.enabled=false
  EOH
  not_if "curl -s --cacert /etc/elasticsearch/certs/rootCA.crt -u elastic:#{node['metadata']['elastic_stack']['elastic_super_password']} https://localhost:9200/_index_template | grep filebeat"
  notifies :restart, 'service[filebeat]', :delayed
end

ruby_block 'wait_for_kibana' do
  block do
    require 'net/http'
    require 'uri'
    require 'json'
    require 'openssl'

    kibana_host = 'https://127.0.0.1:5601'
    ca_file = '/etc/elasticsearch/certs/rootCA.crt'
    uri = URI.parse("#{kibana_host}/api/status")
    max_attempts = 30

    max_attempts.times do |attempt|
      begin
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = uri.scheme == 'https'
        http.verify_mode = OpenSSL::SSL::VERIFY_PEER
        http.ca_file = ca_file if http.use_ssl?

        request = Net::HTTP::Get.new(uri.request_uri)
        response = http.request(request)

        if response.code.to_i == 200
          status = JSON.parse(response.body)['status']['overall']['state']
          if ['green', 'yellow'].include?(status)
            Chef::Log.info("Kibana is up and running (status=#{status}) after #{attempt + 1} attempts.")
            break
          else
            Chef::Log.info("Kibana status=#{status}, waiting...")
          end
        else
          Chef::Log.debug("Kibana HTTP check returned #{response.code}, retrying...")
        end
      rescue => e
        Chef::Log.debug("Kibana not ready yet (#{e.message}), retrying...")
      end
      sleep 2
    end
  end
  action :run
end


# Load dashboards into Kibana
execute 'setup filebeat dashboards' do
  command <<-EOH
    filebeat setup \
      -E output.logstash.enabled=false \
      -E output.elasticsearch.hosts=["https://localhost:9200"] \
      -E output.elasticsearch.username=elastic \
      -E output.elasticsearch.password=#{node['metadata']['elastic_stack']['elastic_super_password']} \
      -E output.elasticsearch.ssl.certificate_authorities=["/etc/elasticsearch/certs/rootCA.crt"] \
      -E setup.kibana.host=http://localhost:5601
  EOH
  not_if "curl -s http://localhost:5601/api/saved_objects/_find?type=dashboard | grep filebeat"
end

service 'filebeat' do
  action :enable
end


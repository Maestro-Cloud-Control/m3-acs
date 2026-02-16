sleep 30

packages = %w(
  elasticsearch
  kibana
  logstash
  filebeat
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

files = %w(
  /etc/elasticsearch/elasticsearch.yml
  /etc/kibana/kibana.yml
  /etc/logstash/conf.d/02-beats-input.conf
  /etc/logstash/conf.d/30-elasticsearch-output.conf
  /etc/filebeat/filebeat.yml
)

files.each do |file|
  describe file(file) do
    it { should exist }
  end
end

services = %w(
  elasticsearch.service
  kibana.service
  logstash.service
  filebeat.service
)

services.each do |service|
  describe systemd_service(service) do
    it { should be_installed }
    it { should be_enabled }
    it { should be_running }
  end
end

ports = %w(
  9200
  5601
  5044
)

ports.each do |port|
  describe port(port) do
    it { should be_listening }
  end
end

describe http('http://localhost:5601', max_redirects: 3) do
  its('status') { should cmp 200 }
end

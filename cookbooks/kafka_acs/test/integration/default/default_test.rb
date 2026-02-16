packages = %w(
  default-jre
  zookeeperd
)
packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe user('kafka') do
  it { should exist }
  its('group') { should eq 'kafka' }
end

describe group('sudo') do
  its('members') { should include 'kafka' }
end

describe directory('/opt/kafka') do
  it { should exist }
  it { should be_owned_by 'kafka' }
  it { should be_grouped_into 'kafka' }
  its('mode') { should cmp '0755' }
end

commands = %w(
  java\ --version\ |grep\ "OpenJDK"
  grep\ -q\ "log.dirs=/var/log/kafka-logs"\ /opt/kafka/config/server.properties
)
commands.each do |command|
  describe command(command) do
    its('exit_status') { should eq 0 }
  end
end

services = %w(
  zookeeper.service
  kafka.service
)
services.each do |service|
  describe systemd_service(service) do
    it { should be_installed }
    it { should be_enabled }
    it { should be_running }
  end
end

sleep 15

ports = %w(
  2181
  9092
)
ports.each do |port|
  describe port(port) do
    it { should be_listening }
  end
end
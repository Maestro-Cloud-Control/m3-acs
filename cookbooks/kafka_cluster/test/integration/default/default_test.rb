packages = %w(
  default-jre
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
  grep\ -q\ "log.dirs=/opt/kafka/kafka-logs"\ /opt/kafka/config/kraft/server.properties
)
commands.each do |command|
  describe command(command) do
    its('exit_status') { should eq 0 }
  end
end

services = %w(
  kafka.service
)
services.each do |service|
  describe systemd_service(service) do
    it { should be_installed }
    it { should be_enabled }
    it { should be_running }
  end
end

control 'wait-for-kafka-ports' do
  impact 0.0
  title 'Wait for Kafka ports to be listening'
  describe 'Wait for ports 9092 and 9093' do
    it 'waits up to 30 seconds for both ports to listen' do
      waited = 0
      until (port(9092).listening? && port(9093).listening?) || waited >= 30
        sleep 2
        waited += 2
      end
      expect(port(9092)).to be_listening
      expect(port(9093)).to be_listening
    end
  end
end

ports = %w(
  9092
  9093
)
ports.each do |port|
  describe port(port) do
    it { should be_listening }
  end
end
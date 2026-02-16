# Chef InSpec test for recipe airbyte::default

# The Chef InSpec reference, with examples and extensive documentation, can be
# found at https://docs.chef.io/inspec/resources/

packages = %w(
  docker-ce
  docker-ce-cli
  containerd.io
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe user('airbyte') do
  it { should exist }
  its('shell') { should eq '/bin/false' }
end

describe group('docker') do
  it { should exist }
  its('members') { should include 'airbyte' }
end

describe directory('/opt/airbyte') do
  it { should exist }
  it { should be_owned_by 'root' }
  it { should be_grouped_into 'docker' }
  its('mode') { should cmp '0775' }
end

describe file('/opt/airbyte/run-ab-platform.sh') do
  it { should exist }
  it { should be_executable }
end

describe systemd_service('airbyte.service') do
  before do
    puts "Waiting for containers will be ready.."
    sleep 180
  end
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe port(8000) do
  it { should be_listening }
end

describe http('http://localhost:8000') do
  its('status') { should cmp 401 }
end

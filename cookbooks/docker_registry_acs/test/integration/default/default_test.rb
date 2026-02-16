packages = %w(
  docker-ce
  docker-ce-cli
  containerd.io
  apache2-utils
  httpie
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe group('docker') do
  it { should exist }
end


describe file('/opt/registry/') do
its('type') { should cmp 'directory' }
end

describe file('/opt/registry/docker-compose.yaml') do
  it { should exist }
end

describe systemd_service('docker') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe command('docker ps |grep registry') do
  its('exit_status') { should eq 0 }
end

describe port(5000) do
  it { should be_listening }
end

describe command('curl -v --insecure --silent https://localhost:5000/v2/ 2>&1 | grep "authentication required"') do
  its('exit_status') { should eq 0 }
end


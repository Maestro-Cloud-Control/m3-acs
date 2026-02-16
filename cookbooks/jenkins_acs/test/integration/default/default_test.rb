packages = %w(
  jenkins
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe command('java --version |grep OpenJDK') do
  its('exit_status') { should eq 0 }
end

describe file('/etc/systemd/system/jenkins.service.d/override.conf') do
  it { should exist }
end

describe file('/root/.ssh/id_rsa') do
  it { should exist }
end

describe user('jenkins') do
  it { should exist }
  its('group') { should eq 'jenkins' }
end

describe systemd_service('jenkins') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe port(8080) do
  it { should be_listening }
end

describe http('http://localhost:8080/login') do
  its('status') { should cmp 200 }
end
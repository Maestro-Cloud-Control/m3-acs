packages = %w(
  postgresql
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe user('sonarqube') do
  it { should exist }
  its('group') { should eq 'sonarqube' }
end

describe file('/etc/systemd/system/sonarqube.service') do
  it { should exist }
end

describe command('java --version |grep OpenJDK') do
  its('exit_status') { should eq 0 }
end

describe systemd_service('postgresql') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe systemd_service('sonarqube') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe port(9000) do
  before do
    puts "Waiting for Port 9000 will be ready.."
    sleep 120
  end
  it { should be_listening }
end

describe http('http://localhost:9000/') do
  its('status') { should cmp 200 }
end
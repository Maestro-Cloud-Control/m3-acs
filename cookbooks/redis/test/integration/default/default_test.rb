packages = %w(
  tar
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe user('redis') do
  it { should exist }
  its('group') { should eq 'redis' }
end

describe file('/etc/redis/6379.conf') do
  it { should exist }
end

describe file('/var/lib/redis') do
its('type') { should cmp 'directory' }
end

describe systemd_service('redis@6379') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe port(6379) do
  it { should be_listening }
end

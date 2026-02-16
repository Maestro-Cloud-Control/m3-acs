# Redis Integration Tests

describe port(6379) do
  it { should be_listening }
end

describe port(26379) do
  it { should be_listening }
end

describe service('redis') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe service('redis-sentinel') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe file('/etc/redis/redis.conf') do
  it { should exist }
  it { should be_readable }
end

describe file('/etc/redis/sentinel.conf') do
  it { should exist }
  it { should be_readable }
end

describe file('/var/log/redis') do
  it { should exist }
  it { should be_directory }
end

describe command('redis-cli --version') do
  its('exit_status') { should eq 0 }
end

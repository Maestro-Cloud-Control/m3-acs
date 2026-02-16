packages = %w(
  nginx
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe user('nginx') do
  it { should exist }
  its('group') { should eq 'nginx' }
end

describe systemd_service('nginx') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe port(80) do
  it { should be_listening }
end

describe port(443) do
  it { should be_listening }
end

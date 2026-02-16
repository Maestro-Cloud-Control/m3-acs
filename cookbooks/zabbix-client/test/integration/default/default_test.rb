packages = %w(
  zabbix-agent2
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe file('/etc/zabbix/zabbix_agent2.conf') do
  it { should exist }
end

describe systemd_service('zabbix-agent2') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe port(10050) do
  it { should be_listening }
end

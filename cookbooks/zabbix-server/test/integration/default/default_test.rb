packages = %w(
  apache2
  libapache2-mod-php
  php-mysql
  mysql-client
  zabbix-server-mysql
  zabbix-frontend-php
  zabbix-agent
  zabbix-sql-scripts
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe file('/etc/apache2/sites-enabled/zabbix.conf') do
  it { should exist }
end

describe file('/etc/zabbix/zabbix_server.conf') do
  it { should exist }
end

describe command('mysql -e "use zabbix; show tables" |grep users') do
  its('exit_status') { should eq 0 }
end

describe systemd_service('apache2') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe systemd_service('mysql') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe systemd_service('zabbix-server') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe systemd_service('zabbix-agent') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe port(81) do
  it { should be_listening }
end

describe http('http://localhost:81/') do
  its('status') { should cmp 200 }
end
packages = %w(
  mariadb-common
  mariadb-client
  mariadb-server
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe service('mariadb') do
  it { should be_enabled }
  it { should be_running }
end

describe port(3306) do
  it { should be_listening }
end

describe command('mariadb -e "show databases" |grep sys') do
  its('exit_status') { should eq 0 }
end
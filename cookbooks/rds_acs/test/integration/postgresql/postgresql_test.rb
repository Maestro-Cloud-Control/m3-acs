packages = %w(
  postgresql-common
  postgresql-client-common
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe user('postgres') do
  it { should exist }
  its('group') { should eq 'postgres' }
end

describe systemd_service('postgresql') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe port(5432) do
  before do
    puts "Waiting for Port will be ready.."
    sleep 10
  end
  it { should be_listening }
end

describe command('su postgres -c "psql --list" |grep postgres') do
  its('exit_status') { should eq 0 }
end
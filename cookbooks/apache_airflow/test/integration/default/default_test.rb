packages = %w(
  build-essential
  default-libmysqlclient-dev
  pkg-config
  python3-dev
  python3-pip
  python3-virtualenv
  mysql-server-8.0
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe pip('apache-airflow') do
  it { should be_installed }
end

services = %w(
  airflow-webserver.service
  airflow-scheduler.service
)
services.each do |service|
  describe systemd_service(service) do
    it { should be_installed }
    it { should be_enabled }
    it { should be_running }
  end
end

describe port(8080) do
  before do
    puts "Waiting for Port 8080 will be ready.."
    sleep 60
  end
  it { should be_listening }
end

describe http('http://localhost:8080/login/') do
  its('status') { should cmp 200 }
end

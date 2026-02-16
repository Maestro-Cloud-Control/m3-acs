# Chef InSpec test for recipe airbyte::default

# The Chef InSpec reference, with examples and extensive documentation, can be
# found at https://docs.chef.io/inspec/resources/

packages = %w(
  postgresql
  bareos
  bareos-webui
  apache2
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe directory('/usr/lib/bareos/scripts/') do
  it { should exist }
end

describe file('/etc/bareos/bareos-dir.d/console/admin.conf') do
  it { should exist }
  it { should be_owned_by 'bareos' }
  it { should be_grouped_into 'bareos' }
  its('mode') { should cmp '0600' }
end

describe command("apache2ctl\ -M\ |grep\ proxy_fcgi") do
  its('exit_status') { should eq 0 }
end

describe command("apache2ctl\ -M\ |grep\ setenvif") do
  its('exit_status') { should eq 0 }
end

services = %w(
  bareos-dir.service
  bareos-sd.service
  bareos-fd.service
  apache2.service
)

services.each do |service|
  describe systemd_service(service) do
    it { should be_installed }
    it { should be_enabled }
    it { should be_running }
  end
end

describe port(8800) do
  it { should be_listening }
end

describe http('http://localhost:8800', max_redirects: 3) do
  its('status') { should cmp 200 }
end
# Test for apache2
describe service('apache2') do
  it { should be_enabled }
  it { should be_running }
end

describe file('/etc/apache2/sites-available/apache_app.conf') do
  it { should exist }
  its('owner') { should eq 'root' }
  its('group') { should eq 'root' }
  its('mode') { should cmp '0644' }
end

describe port(81) do
  it { should be_listening }
end

# Test for PHP
describe package('php-pear') do
  it { should be_installed }
end

describe package('libapache2-mod-php') do
  it { should be_installed }
end

describe package('php-mysql') do
  it { should be_installed }
end

# Test for MySQL
describe service('mysql') do
  it { should be_enabled }
  it { should be_running }
end

describe port(3306) do
  it { should be_listening }
end

# Test for application
describe directory('/var/www/html') do
  it { should exist }
  its('owner') { should eq 'root' }
  its('group') { should eq 'root' }
  its('mode') { should cmp '0755' }
end

describe file('/var/www/html/db.php') do
  it { should exist }
  its('owner') { should eq 'root' }
  its('group') { should eq 'root' }
  its('mode') { should cmp '0644' }
end
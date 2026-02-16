# Chef InSpec test for recipe airbyte::default

# The Chef InSpec reference, with examples and extensive documentation, can be
# found at https://docs.chef.io/inspec/resources/

packages = %w(
  apache2
  libapache2-mod-php
  mysql-common
  php-common
  php-mysql
  php-bcmath
  php-curl
  php-gd
  php-imagick
  php-mbstring
  php-xml
  php-xmlrpc
  php-soap
  php-intl
  php-zip
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe directory('/var/www/html/wp-admin') do
  it { should exist }
  it { should be_owned_by 'www-data' }
  it { should be_grouped_into 'www-data' }
  its('mode') { should cmp '0750' }
end

describe file('/var/www/html/wp-config.php') do
  it { should exist }
  it { should be_owned_by 'www-data' }
  it { should be_grouped_into 'www-data' }
  its('mode') { should cmp '0640' }
end

commands = %w(
  apache2ctl\ -M\ |grep\ rewrite
  mysql\ -e\ "show\ databases"\ |grep\ wordpress
  mysql\ -e\ "SELECT\ user\ FROM\ mysql.\ user;"\ |grep\ wordpressuser
  grep\ -q\ "NONCE_SALT"\ /var/www/html/wp-config.php
)

commands.each do |command|
  describe command(command) do
    its('exit_status') { should eq 0 }
  end
end

services = %w(
  apache2.service
  mysql.service
)

services.each do |service|
  describe systemd_service(service) do
    it { should be_installed }
    it { should be_enabled }
    it { should be_running }
  end
end

describe port(3306) do
  it { should be_listening }
end

describe port(81) do
  it { should be_listening }
end

describe http('http://localhost:81', max_redirects: 3) do
  its('status') { should cmp 200 }
end
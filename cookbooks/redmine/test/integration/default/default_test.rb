# Chef InSpec test for recipe redmine::default

# The Chef InSpec reference, with examples and extensive documentation, can be
# found at https://docs.chef.io/inspec/resources/

# Check that the 'redmine' user exists
describe user('redmine') do
  it { should exist }
end

# Test Redmine folder is extracted
describe directory('/opt/redmine/') do
  it { should exist }
end

# Test config file exists
describe file("/opt/redmine/redmine-5.1.4/config/database.yml") do
  it { should exist }
end

# Ensure ownership of /opt/redmine
describe directory('/opt/redmine') do
  it { should exist }
  its('owner') { should cmp 'redmine' }
end

# Tests for directory permissions
folders = ['files','log','tmp','public/plugin_assets']
folders.each do |folder|
  describe directory("/opt/redmine/redmine-5.1.4") do
    it { should exist }
    its('mode') { should cmp '0755' }
    its('owner') { should cmp 'redmine' }
  end
end

# Check bundler package installed
describe package('bundler') do
  it { should be_installed }
end

describe port(3000) do
  it { should be_listening }
end

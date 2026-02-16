# Test Kitchen configuration for Jaeger Query Service with Nginx Proxy
describe service('jaeger') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe service('nginx') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe port(16686) do
  it { should be_listening }
  its('addresses') { should include '127.0.0.1' }
end

describe port(443) do
  it { should be_listening }
end

describe user('jaeger') do
  it { should exist }
  its('group') { should eq 'jaeger' }
  its('home') { should eq '/home/jaeger' }
end

describe directory('/opt/jaeger') do
  it { should exist }
  its('owner') { should eq 'jaeger' }
  its('group') { should eq 'jaeger' }
end

describe directory('/var/lib/jaeger') do
  it { should exist }
  its('owner') { should eq 'jaeger' }
  its('group') { should eq 'jaeger' }
end

describe directory('/var/log/jaeger') do
  it { should exist }
  its('owner') { should eq 'jaeger' }
  its('group') { should eq 'jaeger' }
end

describe file('/etc/jaeger/jaeger.yaml') do
  it { should exist }
  its('owner') { should eq 'jaeger' }
  its('group') { should eq 'jaeger' }
end

describe file('/etc/jaeger/ui.json') do
  it { should exist }
  its('owner') { should eq 'jaeger' }
  its('group') { should eq 'jaeger' }
end

describe file('/etc/systemd/system/jaeger.service') do
  it { should exist }
  its('owner') { should eq 'root' }
  its('group') { should eq 'root' }
end

describe file('/usr/local/bin/jaeger') do
  it { should exist }
  it { should be_symlink }
end

describe file('/etc/nginx/.htpasswd_jaeger') do
  it { should exist }
end

describe command('curl -f -k -u admin:admin123 https://localhost/') do
  its('exit_status') { should eq 0 }
end

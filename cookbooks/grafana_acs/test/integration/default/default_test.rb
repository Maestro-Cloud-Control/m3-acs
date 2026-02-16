# Chef InSpec test for recipe grafana_acs::default

# The Chef InSpec reference, with examples and extensive documentation, can be
# found at https://docs.chef.io/inspec/resources/

describe port(3000) do
  it { should be_listening }
end

describe service('grafana-server') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe http('http://localhost:3000') do
  its('status') { should eq 302 }
end

describe http('http://localhost:3000/login') do
  its('status') { should eq 200 }
end
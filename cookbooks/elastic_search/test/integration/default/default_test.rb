describe user('elasticsearch') do
  it { should exist }
  its('group') { should eq 'elasticsearch' }
  its('shell') { should eq '/bin/bash' }
end

describe package('elasticsearch') do
  it { should be_installed }
end

describe service('elasticsearch') do
  it { should be_enabled }
  it { should be_running }
end

describe port(9200) do
  it { should be_listening }
  its('protocols') { should include 'tcp' }
end
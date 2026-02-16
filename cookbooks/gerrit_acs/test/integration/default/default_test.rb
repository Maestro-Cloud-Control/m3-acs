# Test for JDK
describe package('openjdk-17-jdk') do
  it { should be_installed }
end

# Test for gerrit user and group
describe user('gerrit') do
  it { should exist }
  its('group') { should eq 'gerrit' }
end

# Test for gerrit directory
describe directory('/opt/gerrit') do
  it { should exist }
  its('owner') { should eq 'gerrit' }
  its('group') { should eq 'gerrit' }
  its('mode') { should cmp '0755' }
end

describe http('http://localhost:8080/') do
  its('status') { should cmp 200 }
end
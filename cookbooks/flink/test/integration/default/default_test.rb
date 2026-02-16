describe package('openjdk-11-jdk') do
  it { should be_installed }
end

describe file('/usr/local/bin/flink') do
  it { should exist }
end

describe port(8081) do
  it { should be_listening }
end

describe http('http://localhost:8081/') do
  its('status') { should cmp 200 }
end

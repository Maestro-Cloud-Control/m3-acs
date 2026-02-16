describe package('vault') do
  it { should be_installed }
end

describe systemd_service('vault') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe port(8200) do
  it { should be_listening }
end

describe http('http://localhost:8200/ui/vault/init') do
  its('status') { should cmp 200 }
end
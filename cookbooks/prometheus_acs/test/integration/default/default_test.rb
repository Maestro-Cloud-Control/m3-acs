describe user('prometheus') do
  it { should exist }
  its('group') { should eq 'prometheus' }
end

[
  '/etc/prometheus',
  '/var/lib/prometheus'
].each do |directory|
  describe directory(directory) do
    it { should exist }
    it { should be_owned_by 'prometheus' }
    it { should be_grouped_into 'prometheus' }
    its('mode') { should cmp '0755' }
  end
end

describe service('prometheus') do
  it { should be_enabled }
  it { should be_running }
end

describe port(9090) do
  it { should be_listening }
end

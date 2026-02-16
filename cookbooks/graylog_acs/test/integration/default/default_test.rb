describe 'artifactory_acs::install_artifactory' do
  describe user ('graylog') do
    it { should exist }
    # its('group') { should be 'graylog' }
  end
  
  describe systemd_service('graylog_server') do
    it { should be_installed }
    it { should be_enabled }
    it { should be_running }
  end

  describe port(8800) do
    it { should be_listening }
  end

  describe http('http://localhost:8800/') do
    its('status') { should cmp 200 }
  end
end

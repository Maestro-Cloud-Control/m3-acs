describe 'artifactory_acs::install_artifactory' do

  describe user ('artifactory') do
    it { should exist }
  end

  describe group('artifactory') do
    it { should exist }
    its('members') { should include 'artifactory' }
  end

  describe package('jfrog-artifactory-oss') do
    it { should be_installed }
  end

  describe http('http://localhost:8081') do
    its('status') { should cmp 200 }
  end

  describe systemd_service('artifactory') do
    it { should be_installed }
    it { should be_enabled }
    it { should be_running }
  end
end

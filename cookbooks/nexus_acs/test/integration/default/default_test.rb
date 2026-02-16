describe 'nexus_acs::default' do

  describe package("openjdk-8-jdk") do
    it { should be_installed }
  end

  describe group('nexus') do
    it { should exist }
  end

  describe user('nexus') do
    it { should exist }
    it { should belong_to_group 'nexus' }
    it { should have_login_shell '/bin/bash' }
    it { should have_home_directory '/opt/nexus' }
  end

  describe file('/etc/security/limits.d/nexus.conf') do
    it { should exist }
    its('content') { should include 'nexus' }
    its('content') { should include 'nofile 65536' }
  end

  describe file('/etc/security/limits.d/nexus.conf') do
    it { should exist }
    it { should be_file }
    its('mode') { should cmp '0644' }
    its('owner') { should eq 'root' }
    its('group') { should eq 'root' }
    its('content') { should include 'nexus - nofile 65536' }
  end

  describe file("#{Chef::Config[:file_cache_path]}/nexus.tar.gz") do
    it { should exist }
    it { should be_file }
    its('mode') { should cmp '0644' }
  end

  describe systemd_service('nexus.service') do
    it { should be_installed }
    it { should be_enabled }
    it { should be_running }
  end

end
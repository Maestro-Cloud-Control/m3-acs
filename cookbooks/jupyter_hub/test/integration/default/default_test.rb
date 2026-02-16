describe 'jupiter_hub::default' do
    
  %w(python3-pip jupyterhub openssl).each do |pkg|
    describe package(pkg) do
      it { should be_installed }
    end
  end

  describe service('jupyterhub') do
    it { should be_enabled }
    it { should be_running }
  end

  describe user('jupyterhub') do
    it { should exist }
    its('home') { should eq '/home/jupyterhub' }
    its('shell') { should eq '/bin/bash' }
  end

  describe group('sudo') do
    its('members') { should include 'jupyterhub' }
  end

  describe file('/etc/jupyterhub/config/jupyterhub_config.d/01-external-access.py') do
    it { should exist }
    its('mode') { should cmp '0644' }
    its('owner') { should eq 'root' }
    its('group') { should eq 'root' }
    its('content') { should include "c.JupyterHub.hub_ip = '0.0.0.0'" }
  end

end
    
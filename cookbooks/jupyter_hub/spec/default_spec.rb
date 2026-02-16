require 'chefspec'
require 'chefspec/berkshelf'

describe 'jupyter_hub::default' do
  context 'when the platform is debian or ubuntu' do
    let(:chef_run) do
      ChefSpec::ServerRunner.new(platform: 'ubuntu', version: '20.04').converge(described_recipe)
    end

    it 'updates the eporch2 metadata' do
      expect(chef_run).to update_eporch2_meta_data('meta_data').with(name: 'jupyter_hub')
    end
  
    it 'includes the ssl recipe' do
      expect(chef_run).to include_recipe('jupyter_hub::ssl')
    end
  
    %w(python3-pip jupyterhub openssl).each do |pkg|
      it "installs #{pkg} package" do
        expect(chef_run).to install_package(pkg).with(timeout: 1500)
      end
    end
  
    it 'creates a user for JupyterHub' do
      expect(chef_run).to create_user('jupyterhub').with(
        comment: 'User to login into the application via the ui interface',
        home: '/path/to/home',
        shell: '/bin/bash',
        password: ''
      )
    end
  
    it 'unlocks the password for login' do
      expect(chef_run).to run_bash('Unlock the password for login').with(
        code: "usermod --password $(echo \"password\" | openssl passwd -1 -stdin) jupyterhub"
      )
    end
  
    it 'grants sudo privileges to the user' do
      expect(chef_run).to modify_group('sudo').with(members: 'jupyter_user', append: true)
    end
  
    it 'creates the external access configuration file' do
      expect(chef_run).to create_file('/path/to/jupyterhub_config.d/01-external-access.py').with(
        content: "c.JupyterHub.hub_ip = '0.0.0.0'",
        mode: '0644',
        owner: 'root',
        group: 'root'
      )
    end
  
    it 'restarts the JupyterHub service' do
      expect(chef_run).to restart_service('jupyterhub')
    end
    
  end
end

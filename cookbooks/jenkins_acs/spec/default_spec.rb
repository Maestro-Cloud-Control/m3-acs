require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'jenkins_acs::default' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version, file_cache_path: '/var/chef/cache') do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['jenkins']['login_password'] = 'login_password'
      Chef::Config['config_file'] = '/etc/chef/config'
      node.normal['id_key_path'] = '/root/.ssh/id_rsa'
      node.normal['flags_path'] = "#{Chef::Config[:file_cache_path]}/jenkins_flags"
      node.normal['jenkins_users'] = [
        { 'name' => 'admin',
        'privileges' => 'ADMINISTER',
        'password' => node['jenkins']['login_password'],
        'sshkey' => '' }
      ]
    end.converge(described_recipe)
  end

  it 'writes eporch2 metadata name' do
    expect(chef_run).to update_eporch2_meta_data('jenkins')
  end

  it 'includes the corretto-java recipe' do
    expect(chef_run).to include_recipe('corretto-java')
  end

  it 'includes the ssl recipe' do
    expect(chef_run).to include_recipe('jenkins_acs::ssl')
  end

  it 'includes the master recipe' do
    expect(chef_run).to include_recipe('jenkins::master')
  end

  it 'install ruby gem' do
    expect(chef_run).to install_chef_gem('sshkey').with(
      compile_time: true
    )
  end

  it 'creates jenkins service directory' do
    expect(chef_run).to create_directory('/etc/systemd/system/jenkins.service.d').with(
      owner: 'root',
      group: 'root',
      mode: '0755',
      recursive: true
    )
  end

  it 'creates override.conf template' do
    expect(chef_run).to create_template('/etc/systemd/system/jenkins.service.d/override.conf').with(
      source: 'override.conf.erb',
      owner: 'root',
      group: 'root',
      mode: '0644'
    )
    override_conf = chef_run.template('/etc/systemd/system/jenkins.service.d/override.conf')
    expect(override_conf).to notify('service[jenkins]').to(:restart).delayed
  end

  it 'runs use ssh for jenkins executor' do
    if File.exist?("#{chef_run.node['flags_path']}/jenkins-installed")
      expect(chef_run).to run_ruby_block('use ssh for jenkins executor').with(
        action: [:run]
    )
    end
  end

  it 'creates service directory for some flags' do
    expect(chef_run).to create_directory("#{chef_run.node['flags_path']}").with(
      owner: 'root',
      group: 'root',
      mode: '0700',
    )    
  end

  # if !File.exist?(id_key_path)
  #   sshkey = SSHKey.generate(
  #     type: 'RSA',
  #     bits: 4096
  #   )
  
  it 'creates private key directory' do
    expect(chef_run).to create_directory(File.dirname("#{chef_run.node['id_key_path']}")).with(
      owner: 'root',
      group: 'root',
      mode: '0700'
    )
  end

  it 'store public key on disk' do
    expect(chef_run).to create_file_if_missing("#{chef_run.node['id_key_path']}.pub").with(
      owner:   'root',
      group:   'root',
      mode:    '0644'
    )
  end

  it 'Private key backup' do
    expect(chef_run).to create_file_if_missing("#{chef_run.node['flags_path']}/eo-key").with(
      owner:   'root',
      group:   'root',
      mode:    '0600'
    )
  end

  it 'store private key on disk' do
    expect(chef_run).to create_file_if_missing("#{chef_run.node['id_key_path']}").with(
      owner:   'root',
      group:   'root',
      mode:    '0600',
      sensitive: true
    )
  end

  it 'install jenkins plugins' do
    if !File.exist?("#{Chef::Config[:file_cache_path]}/jenkins-plugins.json")
      expect(chef_run).to install_jenkins_acs_install_plugins('Install plugins').with(
        plugins: chef_run.node['jenkins_acs']['default_plugins'],
        flags_path: "#{chef_run.node['flags_path']}"
      )
    end
  end

  it 'creates JenkinsLocationConfiguration template' do
    expect(chef_run).to create_template("#{chef_run.node['jenkins']['master']['home']}/jenkins.model.JenkinsLocationConfiguration.xml").with(
      owner: 'jenkins',
      group: 'jenkins',
      source:  'jenkins.model.JenkinsLocationConfiguration.xml.erb',
      variables: {
        jenkins_url: chef_run.node['metadata']['common']['fqdn']
      }
    )
  end  

  it 'configure jenkins users' do
    if !File.exist?("#{chef_run.node['flags_path']}/jenkins-installed")
      expect(chef_run).to configure_jenkins_acs_configure_users('Configure basic users').with(
        users: chef_run.node['jenkins_users'],
        flags_path: "#{chef_run.node['flags_path']}"
      )
      configure_users = chef_run.jenkins_acs_configure_users('Configure basic users')
      expect(configure_users).to notify('file[Jenkins installed]').to(:create).immediately
    end
  end

  it 'file Jenkins installed' do
    expect(chef_run).to nothing_file('Jenkins installed')
  end
  
  it 'creates template "allow ssh connect in order to use jenkins cli from under admin users"' do
    expect(chef_run).to create_template('update_org.jenkinsci.main.modules.sshd.SSHD.xml.erb').with(
      source: 'org.jenkinsci.main.modules.sshd.SSHD.xml.erb',
      path:   "#{chef_run.node['jenkins']['master']['home']}/org.jenkinsci.main.modules.sshd.SSHD.xml",
      owner: 'jenkins',
      group: 'jenkins',
      mode:   '0755',
      variables: {
        port: chef_run.node['jenkins_acs']['cli']['sshd']['port']
      }
    )
    sshd_template = chef_run.template('update_org.jenkinsci.main.modules.sshd.SSHD.xml.erb')
    expect(sshd_template).to notify('service[jenkins]').to(:restart).immediately
  end  
end

describe 'jenkins_acs::slave' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['jenkins']['login_password'] = 'login_password'
      Chef::Config['config_file'] = '/etc/chef/config'
      # node.run_state['datics'] = {}
      # node.run_state['datics']['jenkins_master'] = [
      #   { 'name' => 'host1', 'fqdn' => 'host1', 'data' => { 'ssh_key' => 'ssh-rsa AAAAB3...' } },
      #   { 't' => 'host2', 'fqdn' => 'host2', 'data' => { 'ssh_key' => 'ssh-rsa AABBCD...' } },
      # ]
    end.converge(described_recipe)
  end

  # it 'includes the corretto-java recipe' do
  #   expect(chef_run).to include_recipe('corretto-java')
  # end

  # it 'pull data_interface_datics' do
  #   expect(chef_run).to pull_data_interface_datics('datics').with(
  #     service: 'jenkins_master'
  #   )
  # end
  
  # it 'create Jenkins user' do
  #   expect(chef_run).to create_user('jenkins').with(
  #     home: '/home/jenkins',
  #     shell: '/bin/bash'
  #   )
  # end

  # it 'creates Jenkins home directory' do
  #   expect(chef_run).to create_directory('/home/jenkins').with(
  #     owner: 'jenkins',
  #     group: 'jenkins',
  #     mode: '0755',
  #     recursive: true
  #   )
  # end

  # it 'push data_interface_datics' do
  #   expect(chef_run).to push_data_interface_datics('datics').with(
  #     service: 'jenkins_slave'
  #   )
  # end

end

describe 'jenkins_acs::slave_lookup' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['jenkins']['login_password'] = 'login_password'
      Chef::Config['config_file'] = '/etc/chef/config'
      # node.run_state['datics'] = {}
      # node.run_state['datics']['jenkins_master'] = [
      #   { 'name' => 'host1', 'fqdn' => 'host1', 'data' => { 'ssh_key' => 'ssh-rsa AAAAB3...' } },
      #   { 't' => 'host2', 'fqdn' => 'host2', 'data' => { 'ssh_key' => 'ssh-rsa AABBCD...' } },
      # ]
    end.converge(described_recipe)
  end

  # it 'pull data_interface_datics' do
  #   expect(chef_run).to pull_data_interface_datics('datics').with(
  #     service: 'jenkins_master'
  #   )
  # end

end


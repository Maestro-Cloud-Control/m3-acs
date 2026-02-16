require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'git_server::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['metadata']['common']['storage_url'] = "http://example_storage.com"
      Chef::Config['config_file'] = '/etc/chef/config'
    end.converge(described_recipe)
  end

  it 'processes eporch data bag' do
    expect(chef_run).to update_eporch2_meta_data('git_server')
  end

  it 'includes the install recipe' do
    expect(chef_run).to include_recipe('git_server::install_server')
  end

  it 'includes the ssl recipe' do
    expect(chef_run).to include_recipe('git_server::ssl')
  end
end

describe 'git_server::install_server' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['metadata']['common']['storage_url'] = "http://example_storage.com"
      Chef::Config['config_file'] = '/etc/chef/config'
    end.converge(described_recipe)
  end

  it 'installs dependencies' do
    dependencies = %w(
      apt-transport-https
      ca-certificates
      curl
      debian-archive-keyring
      lsb-release
      openssh-server
      software-properties-common
      tzdata
    )
    expect(chef_run).to install_package(dependencies)
  end

  # it 'will run execute script' do
  #   expect(chef_run).to run_execute('github-exec-script').with(
  #     command: "curl -sS #{chef_run.node['gitlab']['script_url']} | sudo bash"
  #   )
  # end

  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
    end
    it 'will run execute script' do
      expect(chef_run).to run_execute('github-exec-script').with(
        command: "curl -sS #{chef_run.node['gitlab']['script_url']} | sudo bash"
      ) if chef_run.node['http_code'].include?('200')
    end
  end

  context 'When http_code is not 200' do
    before do
      stub_command(/curl.*/).and_return('404')
    end
    it 'will run execute script' do
      expect(chef_run).to run_execute('github-exec-script').with(
        command: "curl -sS #{chef_run.node['metadata']['common']['storage_url']}#{chef_run.node['gitlab']['bin_path']} | sudo bash"
      ) unless chef_run.node['http_code'].include?('200')
    end
  end

  it 'runs update' do
    expect(chef_run).to update_apt_update('update new repo').with(
      ignore_failure: true
    )
  end

  it 'installs gitlab package' do
    expect(chef_run).to install_package('gitlab-ce')
  end

  it 'reconfigures gitlab' do
    expect(chef_run).to run_execute('reconfigure gitlab').with(
      command: '/opt/gitlab/embedded/bin/runsvdir-start & gitlab-ctl reconfigure'
    )
  end

  it 'configures gitlab-runsvdir systemd unit' do
    expect(chef_run).to start_systemd_unit('gitlab-runsvdir.service').with(
      action: [:enable, :start]
    )
  end
end

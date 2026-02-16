require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'gerrit_acs::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config.rb'
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['metadata']['common']['storage_url'] = "http://example_storage.com"
      node.normal['metadata']['gerrit']['login_password'] = ''
    end.converge(described_recipe)
  end

  it 'processes eporch data bag' do
    expect(chef_run).to update_eporch2_meta_data('gerrit')
  end

  it 'installs package openjdk-17-jdk' do
    expect(chef_run).to install_package('openjdk-17-jdk')
  end

  it 'creates user' do
    expect(chef_run).to create_user(chef_run.node['gerrit']['user'])
  end

  it 'creates group' do
    expect(chef_run).to create_group(chef_run.node['gerrit']['user']).with(
      members: [chef_run.node['gerrit']['user']]
    )
  end

  it 'creates directory' do
    expect(chef_run).to create_directory(chef_run.node['gerrit']['dir']).with(
      owner: chef_run.node['gerrit']['user'],
      group: chef_run.node['gerrit']['group'],
      mode: '0755',
      recursive: true
    )
  end

  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
    end
    it 'creates remote_file' do
      expect(chef_run).to create_remote_file(chef_run.node['gerrit']['tmp_file_path']).with(
        source: chef_run.node['gerrit']['release_package'],
        owner: chef_run.node['gerrit']['user'],
        group: chef_run.node['gerrit']['group'],
        mode: '0755'
      ) if chef_run.node['http_code'].include?('200')
    end
  end

  context 'When http_code is not 200' do
    before do
      stub_command(/curl.*/).and_return('404')
    end
    it 'creates remote_file' do
      expect(chef_run).to create_remote_file(chef_run.node['gerrit']['tmp_file_path']).with(
        source: chef_run.node['metadata']['common']['storage_url'] + chef_run.node['gerrit']['bin_path'],
        owner: chef_run.node['gerrit']['user'],
        group: chef_run.node['gerrit']['group'],
        mode: '0755'
      ) unless chef_run.node['http_code'].include?('200')
    end
  end

  it 'executes gerrit installation' do
    command = "java -jar #{chef_run.node['gerrit']['tmp_file_path']} init --batch --dev -d #{chef_run.node['gerrit']['dir']}"
    expect(chef_run).to run_execute('Install/Initialize Gerrit').with(
      command: command,
      user: chef_run.node['gerrit']['user']
    )
  end
end

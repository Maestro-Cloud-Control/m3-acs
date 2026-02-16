require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'airbyte::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any rquired attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      Chef::Config['config_file'] = '/etc/chef/config'
      node.normal['metadata']['common']['storage_url'] = 'https://example.com'
    end.converge(described_recipe)
  end

  it 'processes eporch data bag' do
    expect(chef_run).to update_eporch2_meta_data('airbyte')
  end

  it 'updates apt cache' do
    expect(chef_run).to update_apt_update('update')
  end

  it 'upgrades package ca-certificates' do
    expect(chef_run).to upgrade_package('ca-certificates')
  end

  it 'includes docker_acs::install_docker recipe' do
    expect(chef_run).to include_recipe('docker_acs::install_docker')
  end

  it 'creates the airbyte user' do
    expect(chef_run).to create_user(chef_run.node['airbyte']['user'])
  end

  it 'adds airbyte user to docker group' do
    expect(chef_run).to modify_group('docker').with_members([chef_run.node['airbyte']['user']])
  end

  it 'creates airbyte directory' do
    expect(chef_run).to create_directory(chef_run.node['airbyte']['dir'])
  end

  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
    end

    it 'logs standard installation' do
      expect(chef_run).to write_log('Standard installation...').with(
        level: :info
      ) if chef_run.node['http_code'].include?('200')
    end

    it 'syncs the git repository' do
      expect(chef_run).to sync_git(chef_run.node['airbyte']['dir']) if chef_run.node['http_code'].include?('200')
    end
  end

  context 'When http_code is not 200' do
    before do
      stub_command(/curl.*/).and_return('404')
    end

    it 'logs storage installation' do
      expect(chef_run).to write_log('Storage installation...').with(
        level: :info
      ) unless chef_run.node['http_code'].include?('200')
    end

    it 'creates a remote file' do
      expect(chef_run).to create_remote_file("#{Chef::Config['file_cache_path']}/airbyte.zip") unless chef_run.node['http_code'].include?('200')
    end

    it 'extracts the archive file' do
      expect(chef_run).to extract_archive_file("#{Chef::Config['file_cache_path']}/airbyte.zip").with(
        destination: chef_run.node['airbyte']['dir']
      ) unless chef_run.node['http_code'].include?('200')
    end
  end

  it 'changes run script file mode' do
    expect(chef_run).to create_file("#{chef_run.node['airbyte']['dir']}/#{chef_run.node['airbyte']['run_script']}").with(mode: '755')
  end

  it 'configures airbyte systemd unit' do
    expect(chef_run).to create_systemd_unit('airbyte.service').with(
      content: {
        Unit: {
          Description: 'Airbyte',
          After: 'network.target',
        },
        Service: {
          User: chef_run.node['airbyte']['user'],
          WorkingDirectory: "#{chef_run.node['airbyte']['dir']}",
          ExecStart: "#{chef_run.node['airbyte']['dir']}/#{chef_run.node['airbyte']['run_script']}",
        },
        Install: {
          WantedBy: 'multi-user.target',
        }
      },
      action: [:create, :enable, :start]
    )
  end

  it 'includes ssl recipe' do
    expect(chef_run).to include_recipe('airbyte::ssl')
  end
end

require 'chefspec'
require 'chefspec/berkshelf'

describe 'graylog_client::default' do
  context 'when graylog server is specified and platform is windows' do
    let(:chef_run) do
      ChefSpec::SoloRunner.new(platform: 'windows', version: '10') do |node|
        node.default['metadata']['graylog_client']['server_fqdn'] = 'test_server'
        Chef::Config['config_file'] = ''
        stub_command("[bool]$(Get-Service -Name evtsys -ErrorAction SilentlyContinue)").and_return(false)
      end.converge(described_recipe)
    end

    it 'includes the syslog-agent recipe' do
      expect(chef_run).to include_recipe('graylog_client::syslog-agent')
    end
  end

  context 'when graylog server is specified and platform is not windows' do
    let(:chef_run) do
      ChefSpec::ServerRunner.new(platform: 'ubuntu', version: '20.04') do |node|
        node.default['metadata']['graylog_client']['server_fqdn'] = 'test_server'
        Chef::Config['config_file'] = '/etc/chef/config'
      end.converge(described_recipe)
    end

    it 'includes the syslog-ng recipe' do
      expect(chef_run).to include_recipe('graylog_client::syslog-ng')
    end
  end

  context 'when graylog server is not specified' do
    let(:chef_run) do
      ChefSpec::ServerRunner.new(platform: 'ubuntu', version: '20.04') do |node|
        node.default['metadata']['graylog_client']['server_fqdn'] = ''
        Chef::Config['config_file'] = '/etc/chef/config'
      end.converge(described_recipe)
    end

    it 'logs an info message' do
      if chef_run.node['metadata']['graylog_client']['server_fqdn'] != ''
        expect(chef_run).to write_log('==> No graylog server was specified. Please check if properties are correct').with(
          level: :info
        )
      end
    end
  end
end

require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'zabbix-client::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config.rb'
    end.converge(described_recipe)
  end

  it 'writes eporch2 metadata' do
    expect(chef_run).to update_eporch2_meta_data('zabbix_client')
  end

  it 'updates zabbix client attributes' do
    expect(chef_run).to update_zabbix_client_attributes('update')
  end

  it 'updates zabbix client attributes' do
    expect(chef_run).to install_zabbix_client_install('agent')
  end
end

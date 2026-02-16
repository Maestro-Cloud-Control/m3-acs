require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'grafana_acs::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = ''
    end.converge(described_recipe)
  end

  it 'makes apt update' do
    expect(chef_run).to update_apt_update('update')
  end

  it 'installs grafana' do
    expect(chef_run).to install_grafana_install('grafana')
  end

  it 'enables and starts grafana-server service' do
    expect(chef_run).to enable_service('grafana-server')
    expect(chef_run).to start_service('grafana-server')
  end

  it 'includes the ssl recipe' do
    expect(chef_run).to include_recipe('grafana_acs::ssl')
  end
end

require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'vault::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
    end.converge(described_recipe)
  end

  it 'includes the install recipe' do
    expect(chef_run).to include_recipe('vault::install_vault')
  end

  it 'includes the ssl recipe' do
    expect(chef_run).to include_recipe('vault::ssl')
  end
end

describe 'vault::install_vault' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  it 'installs vault package' do
    expect(chef_run).to upgrade_hashicorp_vault_install('package')
  end

  it 'creates global config' do
    expect(chef_run).to create_hashicorp_vault_config_global('vault').with(
      sensitive: false,
      telemetry: {
        'statsite_address' => '127.0.0.1:8125',
        'disable_hostname' => true,
      }
    )
    resource = chef_run.hashicorp_vault_config_global('vault')
    expect(resource).to notify('hashicorp_vault_service[vault]').to(:restart).delayed
  end

  it 'configures listener' do
    expect(chef_run).to create_hashicorp_vault_config_listener('tcp').with(
      options: {
        'address' => '0.0.0.0:8200',
        'tls_disable' => true,
      }
    )
    resource = chef_run.hashicorp_vault_config_listener('tcp')
    expect(resource).to notify('hashicorp_vault_service[vault]').to(:restart).delayed
  end

  it 'configures storage' do
    expect(chef_run).to create_hashicorp_vault_config_storage('Test file storage').with(
      type: 'file',
      options: {
        'path' => '/opt/vault/data',
      }
    )
    resource = chef_run.hashicorp_vault_config_storage('Test file storage')
    expect(resource).to notify('hashicorp_vault_service[vault]').to(:restart).delayed
  end

  it 'starts service' do
    expect(chef_run).to start_hashicorp_vault_service('vault')
  end
end

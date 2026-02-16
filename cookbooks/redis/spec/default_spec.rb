require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'redis::default' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config'
    end.converge(described_recipe)
  end

  it 'writes eporch2 metadata name' do
    expect(chef_run).to update_eporch2_meta_data('redis')
  end

  it 'includes the redisio default recipe' do
    expect(chef_run).to include_recipe('redisio::default')
  end

  it 'includes the redisio enable recipe' do
    expect(chef_run).to include_recipe('redisio::enable')
  end

end

require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'strapiio::default' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config'
    end.converge(described_recipe)
  end

  it 'writes eporch2 metadata name' do
    expect(chef_run).to update_eporch2_meta_data('strapiio')
  end

  it 'includes the strapiio::default recipe' do
    expect(chef_run).to include_recipe('strapiio::default')
  end

end

describe 'strapiio::install' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config'
    end.converge(described_recipe)
  end

  it 'installs nodejs package' do
    expect(chef_run).to install_package('nodejs')
  end

  it 'installs npm package' do
    expect(chef_run).to install_package('npm')
  end

  it 'executes npm install for create-strapi' do
    expect(chef_run).to run_execute('install_strapi').with(
      command: 'npm install -g create-strapi@latest',
      not_if: 'npm list -g create-strapi'
    )
  end

end

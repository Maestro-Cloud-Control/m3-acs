require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'minio::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['metadata']['common']['storage_url'] = "http://example_storage.com"
      Chef::Config['config_file'] = '/etc/chef/config'
    end.converge(described_recipe)
  end

  it 'processes eporch data bag' do
    expect(chef_run).to update_eporch2_meta_data('minio')
  end

  it 'includes the install_minio recipe' do
    expect(chef_run).to include_recipe('minio::install_minio')
  end

  it 'includes the ssl recipe' do
    expect(chef_run).to include_recipe('minio::ssl')
  end
end

describe 'minio::install_minio' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['metadata']['common']['storage_url'] = "http://example_storage.com"
      Chef::Config['config_file'] = '/etc/chef/config'
    end.converge(described_recipe)
  end

  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
    end
    it 'downloads minio' do
      expect(chef_run).to create_remote_file("#{Chef::Config['file_cache_path']}/minio.deb").with(
        source: "#{chef_run.node['minio']['source']}#{chef_run.node['release_file']}",
        mode: '0644'
      ) if chef_run.node['http_code'].include?('200')
    end
  end

  context 'When http_code is not 200' do
    before do
      stub_command(/curl.*/).and_return('404')
    end
    it 'downloads minio' do
      expect(chef_run).to create_remote_file("#{Chef::Config['file_cache_path']}/minio.deb").with(
        source: chef_run.node['metadata']['common']['storage_url'] + chef_run.node['minio']['bin_path'],
        mode: '0644'
      ) unless chef_run.node['http_code'].include?('200')
    end
  end

  it 'installs the minio package' do
    expect(chef_run).to install_dpkg_package('minio')
  end

  it 'creates a minio user' do
    expect(chef_run).to create_user(chef_run.node['minio']['user'])
  end

  it 'creates a minio group' do
    expect(chef_run).to create_group(chef_run.node['minio']['group']).with(
      members: [ chef_run.node['minio']['user'] ]
    )
  end

  it 'creates a minio directory' do
    expect(chef_run).to create_directory(chef_run.node['minio']['dir']).with(
      owner: chef_run.node['minio']['user'],
      group: chef_run.node['minio']['group'],
      mode: '0755',
      recursive: true
    )
  end

  it 'creates a minio default file from a template and notifies the minio service to restart' do
    expect(chef_run).to create_template('/etc/default/minio').with(
      source: 'minio.erb',
      owner: 'root',
      group: 'root',
      mode: '0644',
      variables: {
        volume: chef_run.node['minio']['dir'],
        user: chef_run.node['minio']['root_user'],
        password: chef_run.node['minio']['root_pass']
      }
    )
    expect(chef_run.template('/etc/default/minio')).to notify('service[minio]').to(:restart)
  end

  it 'enables and starts the minio service' do
    expect(chef_run).to enable_service('minio')
    expect(chef_run).to start_service('minio')
  end
end

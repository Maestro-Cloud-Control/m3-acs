require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'bareos::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any rquired attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['metadata']['common']['storage_url'] = "http://example_storage.com"
      node.normal['metadata']['bareos_server']['webui_password'] = 'test-123'
      Chef::Config['config_file'] = '/etc/chef/config'
    end.converge(described_recipe)
  end

  it 'processes eporch data bag' do
    expect(chef_run).to update_eporch2_meta_data('bareos')
  end

  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
    end

    it 'creates the bareos remote_file with default attributes' do
      expect(chef_run).to create_remote_file("#{Chef::Config['file_cache_path']}/add_bareos_repositories.sh").with(
          source: chef_run.node['bareos']['reposcript'],
          mode: '0755'
      ) if chef_run.node['http_code'].include?('200')
    end
  end

  context 'When http_code is not 200' do
    before do
      stub_command(/curl.*/).and_return('404')
    end

    it 'creates the bareos remote_file with default attributes' do
      expect(chef_run).to create_remote_file("#{Chef::Config['file_cache_path']}/add_bareos_repositories.sh").with(
          source: chef_run.node['metadata']['common']['storage_url'] + chef_run.node['bareos']['bin_path'],
          mode: '0755',
          action: :create
      ) unless chef_run.node['http_code'].include?('200')
    end
  end

  it 'runs execute command to add bareos repository' do
    expect(chef_run).to run_execute('bareos repository').with(
        command: "#{Chef::Config['file_cache_path']}/add_bareos_repositories.sh"
    )
  end

  it 'updates all packages using apt' do
    expect(chef_run).to update_apt_update('update_all').with(
       ignore_failure: true
    )
  end

  packages = %w(
    postgresql
    bareos
    bareos-webui
  )

  it 'installs packages like postgresql, bareos and bareos-webui' do
    expect(chef_run).to install_package(packages).with(
       options: ['--assume-yes']
    )
  end

  it 'enables and starts services for bareos and apache2' do
    %w(bareos-dir bareos-sd bareos-fd apache2).each do |service_name|
      expect(chef_run).to enable_service(service_name).with(action: [:enable, :start])
    end
  end

  it 'creates and updates the admin.conf template with specific owner, group, and mode' do
     expect(chef_run).to create_template('/etc/bareos/bareos-dir.d/console/admin.conf').with(
        source: 'admin.conf.erb',
        owner: 'bareos',
        group: 'bareos',
        mode: '0600',
        sensitive: true
     )
  end

  it 'runs an execute command to reload the bconsole' do
     expect(chef_run).to run_execute('bconsole reload').with(
        command: 'echo reload | bconsole'
     )
  end
end

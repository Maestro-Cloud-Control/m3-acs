require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'artifactory_acs::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config.rb'
      Chef::Config['file_cache_path'] = ''
      node.normal['metadata']['common']['storage_url'] = 'https://example.com'
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['metadata']['artifactory']['login_password'] = 'somepassword'
    end.converge(described_recipe)
  end

  it 'includes the ssl recipe' do
    expect(chef_run).to include_recipe('artifactory_acs::ssl')
  end

  it 'includes the corretto-java recipe' do
    expect(chef_run).to include_recipe('corretto-java')
  end

  it 'includes the install_artifactory recipe' do
    expect(chef_run).to include_recipe('artifactory_acs::install_artifactory')
  end

  it 'creates a template with an explicit action' do
    expect(chef_run).to create_template_if_missing('/root/export_settings.json')
    expect(chef_run).to create_template_if_missing('/root/import_settings.json')
    expect(chef_run).to create_template_if_missing('/root/backup.sh')
    expect(chef_run).to create_template_if_missing('/root/restore.sh')
  end

  it 'creates a ruby block with an explicit action' do
    expect(chef_run).to run_ruby_block('create_backup_api_key')
  end

  it 'makes a http_request with an explicit action' do
    expect(chef_run).to head_http_request('HEAD http://localhost:8081/')
  end

  it 'configures artifactory admin users' do
    expect(chef_run).to configure_artifactory_acs_configure_artifactory_admin_users('configure_artifactory_admin_users')
  end
end

describe 'artifactory_acs::install_artifactory' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['file_cache_path'] = ''
      node.normal['metadata']['common']['storage_url'] = 'https://example.com'
    end.converge(described_recipe)
  end

  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
      allow_any_instance_of(Chef::Recipe).to receive(:http_code).and_return('200')
    end

    it 'runs execute[add jfrog repo]' do
      expect(chef_run).to execute('add jfrog repo') if chef_run.node['http_code'].include?('200')
    end 
    
    it 'runs apt_update[update all]' do
      expect(chef_run).to update_apt_update('update all') if chef_run.node['http_code'].include?('200')
    end
    
    it 'installs packages' do
      expect(chef_run).to install_package(%w(net-tools jfrog-artifactory-oss)) if chef_run.node['http_code'].include?('200')
    end 
  end

  context 'When http_code is not 200' do
    before do
      stub_command(/curl.*/).and_return('404')
    end

    it 'creates remote_file' do
      expect(chef_run).to create_remote_file(
        "#{Chef::Config['file_cache_path']}/artifactory.deb"
      ) unless chef_run.node['http_code'].include?('200')
    end 
    
    it 'installs package net-tools' do
      expect(chef_run).to install_package('net-tools') unless chef_run.node['http_code'].include?('200')
    end 
    
    it 'installs dpkg_package' do
      expect(chef_run).to install_dpkg_package(
        "#{Chef::Config['file_cache_path']}/artifactory.deb"
      ) unless chef_run.node['http_code'].include?('200')
    end 

  end

  it 'enables and starts service artifactory' do
    expect(chef_run).to start_service('artifactory')
  end
end

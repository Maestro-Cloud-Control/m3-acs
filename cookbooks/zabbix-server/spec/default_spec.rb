require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'zabbix-server::default' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      Chef::Config['config_file'] = '/etc/chef/config'
    end.converge(described_recipe)
  end

  it 'writes eporch2 metadata name' do
    expect(chef_run).to update_eporch2_meta_data('zabbix_server')
  end

  it 'includes the ssl recipe' do
    expect(chef_run).to include_recipe('zabbix-server::ssl')
  end

  it 'includes the install_lamp_stack recipe' do
    expect(chef_run).to include_recipe('zabbix-server::install_lamp_stack')
  end

  it 'includes the install_zabbix_server recipe' do
    expect(chef_run).to include_recipe('zabbix-server::install_zabbix_server')
  end
  
  it 'start zabbix agent service' do
    expect(chef_run).to start_service('zabbix-agent')
  end

  it 'enable zabbix agent service' do
    expect(chef_run).to enable_service('zabbix-agent')
  end

end

describe 'zabbix-server::install_lamp_stack' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  it 'install apache2' do
    expect(chef_run).to install_zabbix_server_install_and_conf_apache2('install_and_conf_apache2')
  end

  it 'includes the php recipe' do
    expect(chef_run).to include_recipe('php')
  end

end

describe 'zabbix-server::install_zabbix_server' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  it 'setup zabbix server' do
    expect(chef_run).to setup_zabbix_server_install_and_conf_zabbix_server('install_and_conf_zabbix_server')
  end

  it 'configure mysql' do
    expect(chef_run).to conf_zabbix_server_install_and_conf_mysql('install_and_conf_mysql')
  end

  it 'configure apache2' do
    expect(chef_run).to conf_zabbix_server_install_and_conf_apache2('install_and_conf_apache2')
  end

  it 'setup zabbix server' do
    expect(chef_run).to start_zabbix_server_install_and_conf_zabbix_server('install_and_conf_zabbix_server')
  end

end

require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'lamp::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config.rb'
      node.normal['metadata']['common']['fqdn'] = ''
      node.normal['metadata']['lamp']['mysql_root_password'] = ''
      node.normal['metadata']['lamp']['mysql_db_name'] = ''
      node.normal['metadata']['lamp']['mysql_username'] = ''
    end.converge(described_recipe)
  end

  it 'writes eporch2 metadata' do
    expect(chef_run).to update_eporch2_meta_data('lamp')
  end

  it 'includes the recipes' do
    expect(chef_run).to include_recipe('lamp::apache')
    expect(chef_run).to include_recipe('lamp::application')
    expect(chef_run).to include_recipe('lamp::mysql')
    expect(chef_run).to include_recipe('lamp::php')
    expect(chef_run).to include_recipe('lamp::ssl')
  end
end

describe 'lamp::apache' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  # it 'disables mpm_prefork module' do
  #   expect(chef_run).to disable_apache2_module('mpm_prefork')
  # end

  it 'configures apache2 service' do
    expect(chef_run).to nothing_service('apache2')
  end

  it 'installs apache2 with default configuration' do
    expect(chef_run).to install_apache2_install('default').with(
      listen: [chef_run.node['apache']['listen_ports']]
    )
  end

  it 'creates the apache config file from template' do
    expect(chef_run).to create_template(chef_run.node['apache2']['conf_file']).with(
      source: 'apache/apache_app.conf.erb',
      owner: 'root',
      group: 'root',
      mode: '0644',
      variables: {
        apache2_dir: chef_run.node['apache2']['dir'],
        apache2_port: chef_run.node['apache']['listen_ports'],
      }
    )
    conf_template = chef_run.template(chef_run.node['apache2']['conf_file'])
    expect(conf_template).to notify('service[apache2]').to(:reload)
  end
end

describe 'lamp::php' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  it 'includes php recipe' do
    expect(chef_run).to include_recipe('php')
  end

  it 'defines service' do
    expect(chef_run).to nothing_service('apache2')
  end

  it 'installs packages' do
    packages = %w(
      php-pear
      libapache2-mod-php
      php-mysql
    )
    expect(chef_run).to install_package(packages).with(
      timeout: 1500
    )
    package = chef_run.package(packages)
    expect(package).to notify('service[apache2]').to(:restart)
  end
end

describe 'lamp::mysql' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['lamp']['mysql_root_password'] = ''
      node.normal['metadata']['lamp']['mysql_db_name'] = ''
      node.normal['metadata']['lamp']['mysql_username'] = ''
    end.converge(described_recipe)
  end

  it 'creates mysql client' do
    expect(chef_run).to create_mysql_client('default')
  end

  it 'creates and starts mysql service' do
    expect(chef_run).to create_mysql_service('default').with(
      version: '8.0',
      bind_address: '0.0.0.0',
      port: '3306',
      data_dir: '/data',
      initial_root_password: chef_run.node['metadata']['lamp']['mysql_root_password']
    )
    expect(chef_run).to start_mysql_service('default')
  end

  it 'waits for service start' do
    expect(chef_run).to run_ruby_block('wait for service start')
  end

  it 'creates and queries mysql database' do
    expect(chef_run).to create_mysql_database(chef_run.node['metadata']['lamp']['mysql_db_name']).with(
      host: chef_run.node['mysql']['host'],
      user: 'root',
      password: chef_run.node['metadata']['lamp']['mysql_root_password'],
      sql: chef_run.node['mysql']['script_create_table'],
      action: [:create, :query]
    )
  end

  it 'creates and grants mysql user' do
    expect(chef_run).to create_mysql_user(chef_run.node['metadata']['lamp']['mysql_username']).with(
      password: chef_run.node['metadata']['lamp']['mysql_user_password'],
      database_name: chef_run.node['metadata']['lamp']['mysql_db_name'],
      host: '%',
      privileges: [:select,:update,:insert,:delete,:create,:alter]
    )
    expect(chef_run).to grant_mysql_user(chef_run.node['metadata']['lamp']['mysql_username'])
  end
end

describe 'lamp::application' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['lamp']['app_gitrepo'] = ''
      node.normal['metadata']['lamp']['app_gitbranch'] = ''
    end.converge(described_recipe)
  end

  it 'deletes apache2 directory if db.php does not exist' do
    expect(chef_run).to delete_directory(chef_run.node['apache2']['dir']).with(
      owner: 'root',
      group: 'root',
      mode: '0755',
      recursive: true
    ) unless File.exist?("#{chef_run.node['apache2']['dir']}/db.php")
  end

  it 'syncs git repo' do
    expect(chef_run).to sync_git(chef_run.node['apache2']['dir']).with(
      repository: chef_run.node['metadata']['lamp']['app_gitrepo'],
      revision: chef_run.node['metadata']['lamp']['app_gitbranch']
    )
  end

  it 'creates db.php from template' do
    expect(chef_run).to create_template("#{chef_run.node['apache2']['dir']}/db.php").with(
      source: 'db/db.php.erb',
      owner: 'root',
      group: 'root',
      mode: '0644',
      variables: {
        user: chef_run.node['metadata']['lamp']['mysql_username'],
        host: chef_run.node['mysql']['host'],
        password: chef_run.node['metadata']['lamp']['mysql_user_password'],
        db_name: chef_run.node['metadata']['lamp']['mysql_db_name'],
      }
    )
  end
end

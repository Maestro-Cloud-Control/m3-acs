require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'apache_airflow::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = ''
      Chef::Config['file_cache_path'] = ''
      node.normal['metadata']['common']['fqdn'] = ''
      node.normal['metadata']['apache_airflow']['mysql_root_password'] = ''
      node.normal['metadata']['apache_airflow']['mysql_user_password'] = ''
      node.normal['metadata']['common']['storage_url'] = 'https://example.com'
    end.converge(described_recipe)
  end

  it 'includes the install dependencies recipe' do
    expect(chef_run).to include_recipe('apache_airflow::install_dependencies')
  end

  it 'includes the install mysql recipe' do
    expect(chef_run).to include_recipe('apache_airflow::install_mysql')
  end

  it 'includes the install recipe' do
    expect(chef_run).to include_recipe('apache_airflow::install_airflow')
  end

  it 'includes the ssl recipe' do
    expect(chef_run).to include_recipe('apache_airflow::ssl')
  end
end

describe 'apache_airflow::install_dependencies' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  it 'updates apt repository' do
    expect(chef_run).to update_apt_update('update')
  end

  packages = %w(
    build-essential
    default-libmysqlclient-dev
    pkg-config
    python3-dev
    python3-pip
    python3-virtualenv
  )

  it "installs packages" do
    expect(chef_run).to install_package(packages) 
  end
end

describe 'apache_airflow::install_mysql' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['apache_airflow']['mysql_root_password'] = ''
      node.normal['metadata']['apache_airflow']['mysql_user_password'] = ''
    end.converge(described_recipe)
  end

  it 'creates and starts mysql_service' do
    expect(chef_run).to create_mysql_service('default').with(
      version: '8.0',
      bind_address: '0.0.0.0',
      port: '3306',
      data_dir: '/data',
      initial_root_password: chef_run.node['metadata']['apache_airflow']['mysql_root_password']
    )
    expect(chef_run).to start_mysql_service('default')
  end

  it 'runs a ruby_block to wait for service to start' do
    expect(chef_run).to run_ruby_block('wait for service start')
  end

  it 'creates mysql_client' do
    expect(chef_run).to create_mysql_client('default')
  end

  it 'creates mysql_database' do
    expect(chef_run).to create_mysql_database('airflow_db').with(
      host: 'localhost',
      user: 'root',
      password: chef_run.node['metadata']['apache_airflow']['mysql_root_password']
    )
  end

  it 'creates and grants mysql_user' do
    expect(chef_run).to create_mysql_user('airflow_user').with(
      password: chef_run.node['metadata']['apache_airflow']['mysql_user_password'],
      database_name: 'airflow_db',
      host: '%'
    )
    expect(chef_run).to grant_mysql_user('airflow_user')
  end
end

describe 'apache_airflow::install_airflow' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['file_cache_path'] = ''
      node.normal['metadata']['apache_airflow']['mysql_root_password'] = ''
      node.normal['metadata']['common']['storage_url'] = 'https://example.com'
    end.converge(described_recipe)
  end

  it 'should log python version' do
    expect(chef_run).to write_log("Node python version: #{chef_run.node['python']['version']}")
  end

  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
    end

    it 'logs standard installation' do
      expect(chef_run).to write_log('Standard installation...').with(level: :info)
    end

    it 'logs python version' do
      expect(chef_run).to write_log("Node python version: #{chef_run.node['python']['version']}").with(level: :info)
    end

    it 'executes airflow installation' do
      expect(chef_run).to run_execute('install airflow') if chef_run.node['http_code'].include?('200')
    end
  end

  context 'When http_code is not 200' do
    before do
      stub_command(/curl.*/).and_return('404')
    end

    it 'logs storage installation' do
      expect(chef_run).to write_log('Storage installation...') unless chef_run.node['http_code'].include?('200')
    end

    it 'creates directory' do
      expect(chef_run).to create_directory(chef_run.node['airflow']['dir']).with(
        user: 'root',
        group: 'root',
        mode: '0755'
      ) unless chef_run.node['http_code'].include?('200')
    end

    it 'creates a remote_file' do
      expect(chef_run).to create_remote_file("#{Chef::Config['file_cache_path']}/airflow.zip").with(
        owner: 'root',
        group: 'root',
        mode: '0755'
      ) unless chef_run.node['http_code'].include?('200')
    end

    it 'extracts archive_file' do
      expect(chef_run).to extract_archive_file("#{Chef::Config['file_cache_path']}/airflow.zip").with(
        destination: chef_run.node['airflow']['dir'],
        overwrite: true
      ) unless chef_run.node['http_code'].include?('200')
    end

    it 'runs python_modules installation' do
      expect(chef_run).to run_execute('install python modules').with(
        cwd: chef_run.node['airflow']['dir']
      ) unless chef_run.node['http_code'].include?('200')
    end
  end

  it 'should execute a command to get config' do
    expect(chef_run).to run_execute('get config')
  end

  it 'should execute a command to configure airflow' do
    expect(chef_run).to run_execute('configure airflow')
  end
end

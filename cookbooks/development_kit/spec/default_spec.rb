require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'development_kit::jdk' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config.rb'
      node.normal['metadata']['common']['fqdn'] = 'example.com'
    end.converge(described_recipe)
  end

  context 'when java_version is not set' do
    it 'installs default-jdk package' do
      expect(chef_run).to install_package('default-jdk')
    end
  end

  context 'when java_version is set' do
    before do
      chef_run.node.normal['java_version'] = 'some_version'
    end

    it 'logs the overridden java version' do
      expect(chef_run).to write_log('java version some_version overridden by maestro-cli command')
    end

    it 'installs openjdk via openjdk_install resource' do
      expect(chef_run).to install_openjdk_install('some_version')
    end
  end

  context 'when build_automation_tool is maven' do
    before do
      chef_run.node.normal['build_automation_tool'] = 'maven'
    end

    it 'includes the maven::default recipe' do
      expect(chef_run).to include_recipe('maven::default')
    end
  end

  context 'when build_automation_tool is gradle' do
    before do
      chef_run.node.normal['build_automation_tool'] = 'gradle'
    end

    it 'installs gradle via snap_package' do
      expect(chef_run).to install_snap_package('gradle').with(channel: 'stable')
    end
  end

  context 'when build_automation_tool is ant' do
    before do
      chef_run.node.normal['build_automation_tool'] = 'ant'
    end

    it 'installs ant package' do
      expect(chef_run).to install_package('ant')
    end
  end

end

describe 'development_kit::nodejs' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config.rb'
      node.normal['metadata']['common']['fqdn'] = 'example.com'
    end.converge(described_recipe)
  end

  it 'includes the nodejs recipe' do
    expect(chef_run).to include_recipe('nodejs')
  end

  it 'includes the nodejs::npm recipe' do
    expect(chef_run).to include_recipe('nodejs::npm')
  end

end


describe 'development_kit::python' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config.rb'
      node.normal['metadata']['common']['fqdn'] = 'example.com'
    end.converge(described_recipe)
  end

  it 'installs necessary packages' do
    %w(
      python3-pip
      build-essential 
      libssl-dev 
      libffi-dev 
      python3-dev
      python3-venv
    ).each do |pkg|
      expect(chef_run).to install_package(pkg).with(timeout: 1500)
    end
  end

  it 'creates a directory for the virtual environment' do
    expect(chef_run).to create_directory('/your/python/venv/path')
  end

  it 'creates the virtual environment' do
    expect(chef_run).to run_execute('create virtual environment').with(command: 'python3 -m venv /your/python/venv/path')
  end
end
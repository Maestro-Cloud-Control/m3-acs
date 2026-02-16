require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'flink::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
    end.converge(described_recipe)
  end

  it 'includes the install recipe' do
    expect(chef_run).to include_recipe('flink::install_flink')
  end

  it 'includes the ssl recipe' do
    expect(chef_run).to include_recipe('flink::ssl')
  end
end

describe 'flink::install_flink' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  it 'updates all apt packages' do
    expect(chef_run).to update_apt_update('update_all').with(
      ignore_failure: true
    )
  end

  it 'installs openjdk-11-jdk' do
    expect(chef_run).to install_package('openjdk-11-jdk')
  end

  it 'creates remote file' do
    expect(chef_run).to create_remote_file('/opt/flink.tgz').with(
      source: "#{chef_run.node['flink']['link']}",
      owner: 'root',
      group: 'root',
      mode: '0755'
    )
  end

  it 'executes tar extraction' do
    if File.exist?('/opt/flink.tgz') && !File.exist?('/usr/local/bin/flink')
      extract_command = %(
        tar xzvf /opt/flink.tgz;
        ln -s /opt/flink-#{chef_run.node['flink']['version']}/bin/flink /usr/local/bin/flink
      )
      expect(chef_run).to run_execute('extract_tar').with(
        command: extract_command,
        cwd: '/opt'
      )
    end
  end
end

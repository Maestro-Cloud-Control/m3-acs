require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'kafka_cluster::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any rquired attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['metadata']['common']['storage_url'] = "http://example_storage.com"
      Chef::Config['config_file'] = '/etc/chef/config'
    end.converge(described_recipe)
  end

  it 'processes eporch data bag' do
    expect(chef_run).to update_eporch2_meta_data('kafka_cluster')
  end

  it 'installs dependencies' do
    packages = %w(
      default-jre
      zookeeperd 
    )
    expect(chef_run).to install_package(packages)
  end

  it 'includes the recipes' do
    expect(chef_run).to include_recipe('kafka_cluster::kafka')
  end
end

describe 'kafka_cluster::kafka' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any rquired attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['metadata']['common']['storage_url'] = "http://example_storage.com"
      Chef::Config['config_file'] = '/etc/chef/config'
    end.converge(described_recipe)
  end

  it 'creates a kafka user' do
    expect(chef_run).to create_user(chef_run.node['kafka']['user']). with(
      shell: '/sbin/nologin'
    )
  end

  it 'creates a kafka group' do
    expect(chef_run).to create_group(chef_run.node['kafka']['group']).with(
      members: [ chef_run.node['kafka']['user'] ],
      append: true
    )
  end

  it 'modify a sudo group' do
    expect(chef_run).to modify_group('sudo').with(
      members: [ chef_run.node['kafka']['user'] ],
      append: true
    )
  end

  it 'creates a kafka directory' do
    expect(chef_run).to create_directory(chef_run.node['kafka']['dir']).with(
      owner: chef_run.node['kafka']['user'],
      group: chef_run.node['kafka']['group'],
      mode: '0755',
      recursive: true
    )
  end

  it 'creates a kafka log directory' do
    expect(chef_run).to create_directory(chef_run.node['kafka']['logdir']).with(
      owner: chef_run.node['kafka']['user'],
      group: chef_run.node['kafka']['group'],
      mode: '0755',
      recursive: true
    )
  end

  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
    end
    it 'downloads kafka' do
      expect(chef_run).to create_remote_file('/tmp/kafka.tgz').with(
        source: chef_run.node['kafka']['source'],
        mode: '0644'
      ) if chef_run.node['http_code'].include?('200')
    end
  end

  context 'When http_code is not 200' do
    before do
      stub_command(/curl.*/).and_return('404')
    end
    it 'downloads kafka' do
      expect(chef_run).to create_remote_file('/tmp/kafka.tgz').with(
        source: "#{chef_run.node['metadata']['common']['storage_url']}#{chef_run.node['kafka']['bin_path']}",
        mode: '0644'
      ) unless chef_run.node['http_code'].include?('200')
    end
  end

  it 'unpack kafka' do
    expect(chef_run).to run_bash('unpack_kafka').with(
      user: chef_run.node['kafka']['user'],
      group: chef_run.node['kafka']['group'],
      cwd: '/tmp',
      code: "tar -xvzf kafka.tgz -C #{chef_run.node['kafka']['dir']} --strip 1"
    )
  end

  it 'creates server.properties from template' do
    expect(chef_run).to create_template("#{chef_run.node['kafka']['dir']}/config/server.properties").with(
      source: 'server.properties.erb',
      owner: chef_run.node['kafka']['user'],
      group: chef_run.node['kafka']['group'],
      mode: '0644',
      variables: {
        kafka_logdir: chef_run.node['kafka']['logdir'],
      }
    )
  end

  it 'configures zookeeper systemd unit' do
    expect(chef_run).to create_systemd_unit('zookeeper.service').with(
      content:{
        Unit: {
          Requires: 'network.target remote-fs.target',
          After: 'network.target remote-fs.target',
        },
        Service: {
          Type: 'simple',
          User: chef_run.node['kafka']['user'],
          ExecStart: "#{chef_run.node['kafka']['dir']}/bin/zookeeper-server-start.sh #{chef_run.node['kafka']['dir']}/config/zookeeper.properties",
          ExecStop: "#{chef_run.node['kafka']['dir']}/bin/zookeeper-server-stop.sh",
          Restart: 'on-abnormal',
        },
        Install: {
          WantedBy: 'multi-user.target',
        }
      },
      action: [:create, :enable]
    )
  end

  it 'runs a ruby_block to wait for service to start' do
    expect(chef_run).to run_ruby_block('wait for service start')
  end

  it 'configures kafka systemd unit' do
    expect(chef_run).to create_systemd_unit('kafka.service').with(
      content: {
        Unit: {
          Requires: 'zookeeper.service',
          After: 'zookeeper.service',
        },
        Service: {
          Type: 'simple',
          User: chef_run.node['kafka']['user'],
          ExecStart: "/bin/sh -c \'#{chef_run.node['kafka']['dir']}/bin/kafka-server-start.sh #{chef_run.node['kafka']['dir']}/config/server.properties > #{chef_run.node['kafka']['logdir']}/kafka.log 2>&1\'",
          ExecStop: "#{chef_run.node['kafka']['dir']}/bin/kafka-server-stop.sh",
          Restart: 'on-abnormal',
        },
        Install: {
          WantedBy: 'multi-user.target',
        }
      },
      action: [:create, :enable, :start]
    )
  end

end
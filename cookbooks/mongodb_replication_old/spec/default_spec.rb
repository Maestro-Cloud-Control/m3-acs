require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'mongodb_replication::install_replication' do
  context 'when the node is a mongodb_primary' do
    let(:chef_run) do
      ChefSpec::ServerRunner.new(platform: platform, version: version) do |node|
        node.automatic['mongodb']['role'] = 'primary'
        node.stub(:role?).and_return(false)
        node.stub(:role?).with('mongodb_primary').and_return(true)
        stub_search('node', 'roles:mongodb_*').and_return(
          [{
            'fqdn' => 'node1.example.com',
            'roles' => ['mongodb_primary'],
          }]
        )
        node.normal['mongodb']['admin']['user'] = 'user'
        node.normal['mongodb']['admin']['pass'] = 'example.com'
        node.normal['ec2']['public_hostname'] = 'host.name'
        node.normal['mongodb']['net']['port'] = '27017'
      end.converge(described_recipe)
    end

    it 'includes the necessary recipes and sets the role to primary' do
      expect(chef_run).to include_recipe('mongodb_replication::install_db')
      expect(chef_run).to include_recipe('mongodb_replication::secure_db')
      expect(chef_run).to include_recipe('mongodb_replication::networking_db')
      expect(chef_run).to include_recipe('mongodb_replication::replicate_db')
      expect(chef_run.node['mongodb']['role']).to eq('primary')
    end
  end

  context 'when the node is a mongodb_secondary' do
    let(:chef_run) do
      ChefSpec::ServerRunner.new(platform: platform, version: version) do |node|
        node.automatic['mongodb']['role'] = 'secondary'
        node.stub(:role?).and_return(false)
        node.stub(:role?).with('mongodb_secondary').and_return(true)
        stub_search('node', 'roles:mongodb_*').and_return(
          [{
            'fqdn' => 'node1.example.com',
            'roles' => ['mongodb_primary'],
          }]
        )
        node.normal['mongodb']['admin']['user'] = 'user'
        node.normal['mongodb']['admin']['pass'] = 'example.com'
        node.normal['ec2']['public_hostname'] = 'host.name'
        node.normal['mongodb']['net']['port'] = '27017'
      end.converge(described_recipe)
    end

    it 'includes the necessary recipes and sets the role to secondary' do
      expect(chef_run).to include_recipe('mongodb_replication::install_db')
      expect(chef_run).to include_recipe('mongodb_replication::secure_db')
      expect(chef_run).to include_recipe('mongodb_replication::networking_db')
      expect(chef_run.node['mongodb']['role']).to eq('secondary')
    end
  end

  context 'when the node is a mongodb_arbiter' do
    let(:chef_run) do
      ChefSpec::ServerRunner.new(platform: platform, version: version) do |node|
        node.automatic['mongodb']['role'] = 'arbiter'
        node.stub(:role?).and_return(false)
        node.stub(:role?).with('mongodb_arbiter').and_return(true)
      end.converge(described_recipe)
    end

    it 'includes the necessary recipes and sets the role to arbiter' do
      expect(chef_run).to include_recipe('mongodb_replication::install_db')
      expect(chef_run).to include_recipe('mongodb_replication::secure_db')
      expect(chef_run).to include_recipe('mongodb_replication::networking_db')
      expect(chef_run.node['mongodb']['role']).to eq('arbiter')
    end
  end
end

describe 'mongodb_replication::install_db' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  it 'checks if there is bash install script' do
    expect(chef_run).to run_bash('install_GPG_key').with(code: /mongodb/)
  end

  it 'checks if it installs mongodb package' do
    expect(chef_run).to install_package('mongodb-org')
  end

  it 'checks if it starts and enables mongod service' do
    expect(chef_run).to start_service('mongod')
    expect(chef_run).to enable_service('mongod')
  end
end

describe 'mongodb_replication::secure_db' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  it 'checks if it adds admin user in db' do
    expect(chef_run).to run_execute('add_admin').with(command: /mongo admin/)
  end

  it 'checks if inserts lines in config file' do
    expect(chef_run).to run_ruby_block('insert_lines')
  end

  it 'checks if it creates security file' do
    expect(chef_run).to create_file('/var/key').with(owner: 'mongodb', group: 'mongodb', mode: '0400')
  end

  it 'checks if it inserts key lines in key file' do
    expect(chef_run).to run_ruby_block('insert_key_lines')
  end

  it 'checks if it restarts mongod service' do
    expect(chef_run).to restart_service('mongod')
  end
end

describe 'mongodb_replication::networking_db' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  it 'checks if it inserts net lines in config' do
    expect(chef_run).to run_ruby_block('insert_net_lines')
  end

  it 'checks if it inserts replication lines in config' do
    expect(chef_run).to run_ruby_block('insert_replication_lines')
  end

  it 'checks if it restarts mongod service' do
    expect(chef_run).to restart_service('mongod')
  end
end

describe 'mongodb_replication::replicate_db' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      stub_search('node', 'roles:mongodb_*').and_return(
        [{
          'fqdn' => 'node1.example.com',
          'roles' => ['mongodb_primary'],
        }]
      )
      node.normal['mongodb']['admin']['user'] = 'user'
      node.normal['mongodb']['admin']['pass'] = 'example.com'
      node.normal['ec2']['public_hostname'] = 'host.name'
      node.normal['mongodb']['net']['port'] = '27017'
    end.converge(described_recipe)
  end

  it 'checks if it restarts service' do
    expect(chef_run).to restart_service('mongod')
  end

  it 'checks if it initiates replica set' do
    expect(chef_run).to run_bash('initiate replicaset').with(code: /rs\.initiate/)
  end
end

require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'mariadb_replication::install_async_replication' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.override['mariadb']['replica']['server_id'] = 0
    end.converge(described_recipe)
  end

  it 'installs mariadb repository' do
    expect(chef_run).to add_mariadb_repository('installs repo')
  end

  context 'when node has mariadb_async_primary role' do
    before do
      allow_any_instance_of(Chef::Node).to receive(:role?) { false }
      allow_any_instance_of(Chef::Node).to receive(:role?).with('mariadb_async_primary').and_return(true)
    end

    it 'installs and creates MariaDB server package' do
      expect(chef_run).to create_mariadb_server_install('package').with(
        version: chef_run.node['mariadb']['version'],
        password: chef_run.node['mariadb']['primary']['root']['password'],
        action: [:install, :create]
      )
    end

    it 'creates MariaDB server configuration' do
      expect(chef_run).to modify_mariadb_server_configuration('MariaDB Server Configuration').with(
        version: chef_run.node['mariadb']['version'],
        mysqld_bind_address: '0.0.0.0',
        replication_server_id: '1',
        replication_options: chef_run.node['mariadb']['replicate_deny']
      )
    end

    it 'grants privileges to MariaDB replica user' do
      expect(chef_run).to grant_mariadb_user(chef_run.node['mariadb']['replica']['user']).with(
        ctrl_password: chef_run.node['mariadb']['primary']['root']['password'],
        password: chef_run.node['mariadb']['replica']['password'],
        host: '%',
        privileges: [:all]
      )
    end

    it 'grants privileges to MariaDB admin user' do
      expect(chef_run).to grant_mariadb_user('admin').with(
        ctrl_password: chef_run.node['mariadb']['primary']['root']['password'],
        password: chef_run.node['mariadb']['admin']['password'],
        host: '%',
        privileges: [:all]
      )
    end
  end

  context 'when node has mariadb_async_replica role' do
    before do
      allow_any_instance_of(Chef::Node).to receive(:role?).with('mariadb_async_replica').and_return(true)
      allow_any_instance_of(Chef::Node).to receive(:role?).with('mariadb_async_primary').and_return(true)
      # stub_search(:node, 'roles:mariadb_async_replica').and_return([{ 'fqdn' => 'replica_node_fqdn', 'mariadb' => { 'replica' => {'server_id' => '1'} } }])
      stub_search(:node, 'roles:mariadb_async_replica').and_return([
        { 'server_id' => 2 },
        { 'server_id' => 3 },
      ])

      stub_search(:node, 'roles:mariadb_async_primary').and_return([
        { 'fqdn' => 'example.com' },
      ])
    end

    it 'installs and creates MariaDB server package' do
      expect(chef_run).to create_mariadb_server_install('package').with(
        version: chef_run.node['mariadb']['version'],
        password: chef_run.node['mariadb']['replica']['root']['password'],
        action: [:install, :create]
      )
    end

    it 'creates MariaDB server configuration' do
      expect(chef_run).to modify_mariadb_server_configuration('MariaDB Server Configuration').with(
        version: chef_run.node['mariadb']['version'],
        replication_server_id: chef_run.node['mariadb']['replica']['server_id'].to_s,
        replication_options: chef_run.node['mariadb']['replicate_deny']
      )
    end

    it 'executes deny replicate mysqldb query' do
      expect(chef_run).to query_mariadb_database('deny replicate mysqldb').with(
        password: chef_run.node['mariadb']['replica']['root']['password'],
        sql: "SET GLOBAL replicate_ignore_db='mysql,information_schema,performance_schema';"
      )
    end

    it 'adds and starts replication' do
      expect(chef_run).to add_mariadb_replication("slave_#{chef_run.node['hostname']}")
      expect(chef_run).to start_mariadb_replication("slave_#{chef_run.node['hostname']}").with(
        password: chef_run.node['mariadb']['replica']['root']['password'],
        master_user: chef_run.node['mariadb']['replica']['user'],
        master_password: chef_run.node['mariadb']['replica']['password'],
        master_host: chef_run.node['mariadb']['replica']['primary_node_fqdn'],
        master_use_gtid: 'current_pos',
        master_connect_retry: '10'
      )
    end

    it 'grants privileges to MariaDB admin user' do
      expect(chef_run).to grant_mariadb_user('admin').with(
        ctrl_password: chef_run.node['mariadb']['primary']['root']['password'],
        password: chef_run.node['mariadb']['admin']['password'],
        host: '%',
        privileges: [:all]
      )
    end
  end

  it 'includes ssl recipe' do
    expect(chef_run).to include_recipe('mariadb_replication::ssl')
  end
end

describe 'mariadb_replication::install_galera_replication' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.override['mariadb']['replica']['server_id'] = 0
    end.converge(described_recipe)
  end

  before do
    stub_search(:node, 'mariadb_galera_first:true').and_return([{}])
  end

  it 'installs mariadb repository' do
    expect(chef_run).to add_mariadb_repository('install')
  end

  it 'installs and creates MariaDB server package' do
    expect(chef_run).to create_mariadb_server_install('package').with(
      version: chef_run.node['mariadb']['version'],
      password: chef_run.node['mariadb']['primary']['root']['password'],
      action: [:install, :create]
    )
  end

  it 'do nothing with service mariadb' do
    expect(chef_run).to nothing_service('mariadb')
  end

  it 'creates MariaDB server configuration' do
    expect(chef_run).to modify_mariadb_server_configuration('MariaDB Server Configuration').with(
      version: chef_run.node['mariadb']['version'],
      mysqld_bind_address: '0.0.0.0'
    )
  end

  context 'when there is a matching node' do
    before do
      allow_any_instance_of(Chef::Node).to receive(:role?).with('mariadb_async_replica').and_return(true)
      stub_search(:node, 'mariadb_galera_first:true').and_return([
        { 'name' => 'node1', 'ip' => '192.168.1.1', 'fqdn' => 'node1.example.com' },
      ])
    end

    it 'creates MariaDB server configuration' do
      expect(chef_run).to join_mariadb_galera_configuration('MariaDB Galera Server Configuration').with(
        version: chef_run.node['mariadb']['version'],
        cluster_name: chef_run.node['mariadb']['galera']['cluster_name'],
        cluster_search_query: "mariadb_galera_cluster_name:#{chef_run.node['mariadb']['galera']['cluster_name']}",
        action: [:create, :join]
      )
    end
  end

  context 'when there is no matching node' do
    before do
      stub_search(:node, 'mariadb_galera_first:true').and_return([])
    end

    it 'creates MariaDB server configuration' do
      expect(chef_run).to bootstrap_mariadb_galera_configuration('MariaDB Galera Server Configuration').with(
        version: chef_run.node['mariadb']['version'],
        cluster_name: chef_run.node['mariadb']['galera']['cluster_name'],
        cluster_search_query: "mariadb_galera_cluster_name:#{chef_run.node['mariadb']['galera']['cluster_name']}",
        action: [:create, :bootstrap]
      )
    end
  end

  it 'starts mariadb service' do
    expect(chef_run).to start_service('mariadb')
  end

  it 'includes ssl recipe' do
    expect(chef_run).to include_recipe('mariadb_replication::ssl')
  end
end

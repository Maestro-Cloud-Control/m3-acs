require 'spec_helper'

describe 'postgresql_cluster::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: 'ubuntu', version: '22.04') do |node|
      node.automatic['metadata']['postgresql_cluster'] = {
        'unique_id' => 'test-cluster',
        'node_id' => '1',
        'node_role' => 'master',
        'domain' => 'test.local',
        'cluster_password' => 'testpass',
        'replication_password' => 'replpass'
      }
    end.converge(described_recipe)
  end

  it 'includes the install_postgresql recipe' do
    expect(chef_run).to include_recipe('postgresql_cluster::install_postgresql')
  end

  it 'includes the configure_master recipe for master nodes' do
    expect(chef_run).to include_recipe('postgresql_cluster::configure_master')
  end

  it 'includes the configure_ssl recipe' do
    expect(chef_run).to include_recipe('postgresql_cluster::configure_ssl')
  end
end

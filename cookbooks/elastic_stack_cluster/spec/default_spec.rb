require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'elastic_stack::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  # it 'creates elastic search user' do
  #   expect(chef_run).to create_elasticsearch_user('elasticsearch').with(
  #     username: 'elasticsearch',
  #     groupname: 'elasticsearch',
  #     shell: '/bin/bash',
  #     comment: 'Elasticsearch User'
  #   )
  # end

  # it 'configures elastic search' do
  #   expect(chef_run).to install_elasticsearch_install('elasticsearch').with(
  #     type: 'package'
  #   )
  # end

  # it 'configures elastic search' do
  #   expect(chef_run).to manage_elasticsearch_configure('elasticsearch')
  # end

  # it 'enables and starts elastic search service' do
  #   expect(chef_run).to configure_elasticsearch_service('elasticsearch').with(
  #     service_actions: [:enable, :start]
  #   )
  # end
end

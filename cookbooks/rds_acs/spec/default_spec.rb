require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

# describe 'rds_acs::default' do
#   let(:chef_run) do
#     ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
#       # Set any rquired attributes here
#       node.normal['metadata']['common']['fqdn'] = 'example.com'
#       node.normal['metadata']['common']['storage_url'] = "http://example_storage.com"
#       Chef::Config['config_file'] = '/etc/chef/config'
#     end.converge(described_recipe)
#   end

#   it 'processes eporch data bag' do
#     expect(chef_run).to get_attribute_rds_acs_creds ('creds')
#   end

#   it 'installs dependencies' do
#     dependencies = %w(
#       ca-certificates
#     )
#     expect(chef_run).to install_package(dependencies)
#   end
# end

  describe 'rds_acs::mariadb' do
    let(:chef_run) do
      ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
        # Set any rquired attributes here
        node.normal['metadata']['common']['fqdn'] = 'example.com'
        node.normal['metadata']['common']['storage_url'] = "http://example_storage.com"
        Chef::Config['config_file'] = '/etc/chef/config'
      end.converge(described_recipe)
    end
  
    it 'installs mariadb repository' do
      expect(chef_run).to add_mariadb_repository('installs repo'), with(
        version: node['rds_acs']['mariadb']['version']
      )
    end
  

  
end
require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'chef_epc::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
        node.normal['chef']['epc']['conf']['status'] = 'not configured'
        node.normal['metadate']['chef_epc']['domain_name'] = 'examlple.com'
    end.converge(described_recipe)
  end

  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
    end

    it 'logs standard installation' do
      expect(chef_run).to write_log('Standard installation...').with(level: :info)
    end
    
    it 'downloads chef server source' do
      expect(chef_run).to create_remote_file('/tmp/chef-server.deb').with(
        source: "#{chef_run.node['chef']['epc']['package']['source']}"
      )
    end
  end

  context 'When http_code is not 200' do
    before do
      stub_command(/curl.*/).and_return('404')
    end

    it 'logs storage installation' do
      expect(chef_run).to write_log('Storage installation...').with(level: :info)
    end

    it 'downloads chef server source' do
      expect(chef_run).to create_remote_file('/tmp/chef-server.deb').with(
        source: "#{chef_run.node['metadata']['common']['storage_url'] + chef_run.node['chef']['epc']['bin_path']}"
      )
    end
  end

  

  it 'installs chef server package' do
    expect(chef_run).to install_dpkg_package('chef-server.deb').with(
      source: '/tmp/chef-server.deb'
    )
  end

  it 'creates config dir' do
    expect(chef_run).to create_directory("#{chef_run.node['chef']['epc']['conf']['dir']}").with(
      owner: 'root',
      group: 'root',
      mode: '0755',
    )    
  end

  it 'installs snapd package' do
    expect(chef_run).to install_package('snapd')
  end

  it 'enables and starts snapd package' do
    expect(chef_run).to enable_service('snapd')
    expect(chef_run).to start_service('snapd')
  end

  it 'installs certbot by snapd' do
    expect(chef_run).to run_execute('snap install --classic certbot')
  end

  it 'generates ssl cert via certbot' do
    expect(chef_run).to run_bash('generate ssl cert via certbot').with(
      code: <<-EOH
      certbot certonly --standalone -n --domains #{chef_run.node['metadate']['chef_epc']['domain_name']} --agree-tos --register-unsafely-without-email
      EOH
    )
  end

  it 'configure chef server' do
    expect(chef_run).to configure_chef_epc_configure_chef_server('configure_chef_server').with(
      api_fqdn:                      "#{chef_run.node['metadate']['chef_epc']['domain_name']}",
      path_to_ssl_certificate:       "/etc/letsencrypt/live/#{chef_run.node['metadate']['chef_epc']['domain_name']}/fullchain.pem",
      path_to_ssl_certificate_key:   "/etc/letsencrypt/live/#{chef_run.node['metadate']['chef_epc']['domain_name']}/privkey.pem",
    ) unless chef_run.node['chef']['epc']['conf']['status'] == 'configured'
  end

end

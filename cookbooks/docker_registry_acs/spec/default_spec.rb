require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'docker_registry_acs::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config.rb'
      node.normal['metadata']['common']['fqdn'] = {}
      node.normal['metadata']['common']['storage_url'] = "http://example_storage.com"
      node.normal['metadata']['docker_registry']['login_password'] = 'testpasswd'
    end.converge(described_recipe)
  end

  it 'writes eporch2 metadata' do
    expect(chef_run).to update_eporch2_meta_data('docker_registry')
  end

  it 'includes the docker_acs install_docker recipe' do
    expect(chef_run).to include_recipe('docker_acs::install_docker')
  end

  packages = %w(
    pass
    apache2-utils
    httpie
  )

  it 'installs packages' do
    expect(chef_run).to install_package(packages)
  end

  it 'creates directory' do
    expect(chef_run).to create_directory('/opt/registry/').with(
      owner: 'root',
      group: 'root',
      mode: '0755'
    )
  end
 
  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
    end
    it 'creates remote file' do
      expect(chef_run).to create_remote_file('/usr/local/bin/docker-compose').with(
        source: "#{chef_run.node['docker']['registry']['download_url']}",
        owner: 'root',
        group: 'root',
        mode: '0755'
      ) if chef_run.node['http_code'].include?('200')
    end
  end

  context 'When http_code is not 200' do
    before do
      stub_command(/curl.*/).and_return('404')
    end
    it 'creates remote file' do
      expect(chef_run).to create_remote_file('/usr/local/bin/docker-compose').with(
        source: chef_run.node['metadata']['common']['storage_url'] + chef_run.node['docker']['registry']['bin_path'],
        owner: 'root',
        group: 'root',
        mode: '0755'
      ) unless chef_run.node['http_code'].include?('200')
    end
  end

  it 'creates link' do
    expect(chef_run).to create_link("#{chef_run.node['docker']['registry']['base']['dir']}/docker-compose").with(
      to: '/usr/local/bin/docker-compose'
    )
  end

  it 'creates directories' do
    expect(chef_run).to create_directory("#{chef_run.node['docker']['registry']['base']['dir']}").with(
      owner: 'root',
      group: 'root',
      mode: '0755',
      recursive: true
    )
    expect(chef_run).to create_directory("#{chef_run.node['docker']['registry']['base']['dir']}/conf").with(
      owner: 'root',
      group: 'root',
      mode: '0755',
      recursive: true
    )
  end

  it 'creates template' do
    expect(chef_run).to create_template("#{chef_run.node['docker']['registry']['base']['dir']}/docker-compose.yaml").with(
      source: 'docker-compose.yaml.erb',
      owner: 'root',
      group: 'root',
      mode: '0755'
    )
  end

  it 'creates ssl cert' do
    expect(chef_run).to create_template("#{chef_run.node['docker']['registry']['cache']['dir']}/docker_ca.crt").with(
      source: 'docker_ca.crt.erb'
    )
  end

  it 'creates ssl key' do
    expect(chef_run).to create_template("#{chef_run.node['docker']['registry']['cache']['dir']}/docker_ca.key").with(
      source: 'docker_ca.key.erb'
    )
  end

  it 'creates ssl certificate' do
    expect(chef_run).to create_ssl_certificate('docker_registry_acs').with(
      namespace:     chef_run.node['metadata']['common']['fqdn'],
      key_source:    'self-signed',
      cert_source:   'with_ca',
      ca_cert_path:  "#{chef_run.node['docker']['registry']['cache']['dir']}/docker_ca.crt",
      ca_key_path:   "#{chef_run.node['docker']['registry']['cache']['dir']}/docker_ca.key",
      cert_path:     "#{chef_run.node['docker']['registry']['base']['dir']}/conf/docker.crt",
      key_path:      "#{chef_run.node['docker']['registry']['base']['dir']}/conf/docker.key"
    )
  end

  it 'creates directories with certs' do
    expect(chef_run).to create_directory("#{chef_run.node['docker']['registry']['sert_dir']}/#{chef_run.node['metadata']['common']['fqdn']}:5000//").with(
      owner: 'root',
      group: 'root',
      mode: '0755',
      recursive: true
    )
  end

  it 'executes crt command' do
    command = "cp '#{chef_run.node['docker']['registry']['cache']['dir']}/docker_ca.crt' '/etc/docker/certs.d/#{chef_run.node['metadata']['common']['fqdn']}:5000/ca.crt'"
    expect(chef_run).to run_execute('crt').with(
      command: command
    )
  end

  # it 'pushes datics' do
  #   expect(chef_run).to push_data_interface_datics('datics').with(
  #     service: 'docker_registry'
  #   )
  # end

  it 'creates account' do
    htpswd_cmd = "htpasswd -Bbc #{chef_run.node['docker']['registry']['base']['dir']}/conf/registry.htpasswd admin #{chef_run.node['metadata']['docker_registry']['login_password']}"
    expect(chef_run).to run_execute('create_eo_account').with(
      command: htpswd_cmd,
      creates: "#{chef_run.node['docker']['registry']['base']['dir']}/conf/registry.htpasswd"
    )
  end

  it 'runs docker-compose' do
    expect(chef_run).to run_execute('run docker compose').with(
      cwd: "#{chef_run.node['docker']['registry']['base']['dir']}",
      user: 'root',
      command: './docker-compose up -d'
    )
  end
end

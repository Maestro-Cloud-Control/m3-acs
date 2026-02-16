require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'docker_acs::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config.rb'
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['metadata']['docker']['cluster_id'] = '0'
      node.run_state['datics'] = {}
      node.run_state['datics']["docker_master_#{cluster_id}"] = nil
    end.converge(described_recipe)
  end

  let(:cluster_id) { 0 }

  it 'includes the ssl recipe' do
    expect(chef_run).to include_recipe('docker_acs::ssl')
  end

  it 'writes eporch2 metadata' do
    expect(chef_run).to update_eporch2_meta_data('docker')
  end

  it 'installs ca-certs package' do
    expect(chef_run).to upgrade_package('ca-certificates')
  end

  # it 'pulls data interface datics' do
  #   expect(chef_run).to pull_data_interface_datics('datics').with(
  #     service: 'docker_registry'
  #   )
  # end

  context 'when docker_master is nil' do
    it 'sets mode' do
      if chef_run.node.run_state['datics']["docker_master_#{cluster_id}"].nil?
        include_recipe 'docker_acs::master'
      else
        include_recipe 'docker_acs::worker'
      end
    end
  end

  it 'includes the registry_search recipe' do
    expect(chef_run).to include_recipe('docker_acs::registry_search')
  end
end

describe 'docker_acs::get_keys' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  it 'includes the ssl_config recipe' do
    expect(chef_run).to create_directory('/etc/docker').with(
      owner: 'root',
      group: 'root',
      mode: '0600'
    )
  end

  it 'uses docker_acs get keys' do
    expect(chef_run).to get_docker_acs_keys('get')
  end
end

describe 'docker_acs::install_docker' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  it 'adds apt repository' do
    expect(chef_run).to add_apt_repository('docker').with(
      uri: chef_run.node['docker_acs']['download_url'],
      key: [chef_run.node['docker_acs']['download_url_key']],
      components: ['stable'],
      arch: 'amd64'
    )
  end

  it 'uses docker_acs get keys' do
    %w(
      apt-transport-https
      ca-certificates
      curl
      software-properties-common
      docker-ce
      docker-ce-cli
      containerd.io
    ).each do |pkg|
      expect(chef_run).to install_package(pkg).with(timeout: 1500)
    end
  end
end

describe 'docker_acs::master' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['file_cache_path'] = '/var/cache'
      node.normal['metadata']['docker']['cluster_id'] = '0'
    end.converge(described_recipe)
  end

  it 'includes the install recipe' do
    expect(chef_run).to include_recipe('docker_acs::install_docker')
  end

  it 'includes the ssl_config recipe' do
    expect(chef_run).to include_recipe('docker_acs::ssl_config')
  end

  it 'includes the get_keys recipe' do
    expect(chef_run).to include_recipe('docker_acs::get_keys')
  end

  # it 'pulls data interface datics' do
  #   expect(chef_run).to push_data_interface_datics('datics').with(
  #     service: "docker_master_#{chef_run.node['metadata']['docker']['cluster_id']}"
  #   )
  # end

  it 'inits docker service' do
    expect(chef_run).to nothing_service('docker').with(
      provider: Chef::Provider::Service::Systemd,
      supports: {
        status: true,
        stop: true,
        restart: true,
        start: true,
      }
    )
  end

  it 'executes systemctl daemon-reload' do
    expect(chef_run).to nothing_execute('systemctl daemon-reload').with(
      command: 'systemctl daemon-reload'
    )
  end

  it 'create template for docker service' do
    expect(chef_run).to create_template(
      '/etc/systemd/system/multi-user.target.wants/docker.service'
    ).with(
      source: 'docker_opts.erb',
      manage_symlink_source: true,
      variables: {
        cert_path: chef_run.node['docker_acs']['cert_path'],
        key_path: chef_run.node['docker_acs']['key_path'],
      }
    )
  end

  it 'init swarm' do
    expect(chef_run).to run_execute('init_swarm').with(
      command: "docker swarm init --advertise-addr #{chef_run.node['ipaddress']} && touch #{Chef::Config[:file_cache_path]}/swarm_init.sem",
      creates: "#{Chef::Config[:file_cache_path]}/swarm_init.sem"
    )
  end

  it 'init swarm ui' do
    if File.exist?("#{Chef::Config[:file_cache_path]}/swarmpit-installed")
      expect(chef_run).to run_execute('init_swarm_ui').with(
        command: lazy do
          <<-EOS
            docker run --tty --rm \
              --name swarmpit-installer \
              --volume /var/run/docker.sock:/var/run/docker.sock \
              -e INTERACTIVE=0 \
              -e ADMIN_USERNAME='admin' \
              -e ADMIN_PASSWORD=#{node['metadata']['docker']['swarmpit_login_password']} \
              swarmpit/install:1.8
          EOS
        end,
        user: 'root',
        group: 'root'
      )
    end
  end

  it 'checks if swarmpit installed' do
    expect(chef_run).to nothing_file('Swarmpit installed').with(
      path: "#{Chef::Config[:file_cache_path]}/swarmpit-installed"
    )
  end
end

describe 'docker_acs::registry_search' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  # it 'pulls data interface datics' do
  #   expect(chef_run).to pull_data_interface_datics('datics').with(
  #     service: 'docker_registry'
  #   )
  # end

  it 'uses docker_acs get keys' do
    expect(chef_run).to update_docker_acs_registry_search('update')
  end
end

describe 'docker_acs::ssl_config' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  it 'creates directory' do
    expect(chef_run).to create_directory('/usr/share/ca-certificates/docker')
  end

  it 'creates template for docker cert' do
    expect(chef_run).to create_template('/usr/share/ca-certificates/docker/docker_acs_ca.crt').with(
      source: 'docker_acs_ca.crt.erb'
    )
  end

  it 'checks if file not contains .crt' do
    if File.readlines('/etc/ca-certificates.conf').grep(/docker_acs_ca.crt/).empty?
      expect(chef_run).to run_ruby_block('append_docker_ca_cert')
    end
  end

  it 'runs execute update ca certs' do
    expect(chef_run).to nothing_execute('update-ca-certificates').with(
      command: '/usr/sbin/update-ca-certificates'
    )
  end
end

describe 'docker_acs::worker' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['ipaddress'] = '0.0.0.0'
      node.normal['metadata']['docker']['cluster_token'] = 'sometoken'
    end.converge(described_recipe)
  end

  it 'includes install_docker recipe' do
    expect(chef_run).to include_recipe('docker_acs::install_docker')
  end

  it 'executes join swarm' do
    expect(chef_run).to run_execute('join_swarm').with(
      command: /docker swarm join/,
      creates: "#{Chef::Config[:file_cache_path]}/swarm_join.sem"
    )
  end
end

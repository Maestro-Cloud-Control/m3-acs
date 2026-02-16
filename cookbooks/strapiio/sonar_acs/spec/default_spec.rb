require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'sonar_acs::default' do
  context 'When all attributes are default, on Ubuntu20.04' do
    let(:chef_run) do
      # ChefSpec runner
      ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
        # Set any required attributes here
        Chef::Config['config_file'] = '/etc/chef/config.rb'
        node.normal['metadata']['common']['storage_url'] = 'http://example.com'
        node.normal['sonarqube']['version'] = '0.0'
        node.normal['name'] = 'somenode'
        node.normal['metadata']['common']['fqdn'] = ''
        node.normal['metadata']['sonar']['login_password'] = ''
      end.converge(described_recipe)
    end

    it 'writes eporch2 metadata' do
      expect(chef_run).to update_eporch2_meta_data('sonar')
    end

    it 'includes sonar_acs::ssl recipe' do
      expect(chef_run).to include_recipe('sonar_acs::ssl')
    end

    it 'includes corretto-java recipe' do
      expect(chef_run).to include_recipe('corretto-java')
    end

    it 'includes sonar_acs::install_and_conf_a_sonar_db recipe' do
      expect(chef_run).to include_recipe('sonar_acs::install_and_conf_a_sonar_db')
    end

    it 'includes sonar_acs::install_sonar recipe' do
      expect(chef_run).to include_recipe('sonar_acs::install_sonar')
    end
  end
end

describe 'sonar_acs::install_and_conf_a_sonar_db' do
  context 'When all attributes are default, on Ubuntu20.04' do
    let(:chef_run) do
      ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
        # Set any required attributes here
        node.normal['sonarqube']['jdbc']['username'] = 'sonar_user'
        node.normal['metadata']['sonar']['db_user_password'] = 'sonar_password'
        node.normal['metadata']['sonar']['db_root_password'] = 'root_password'
        node.normal['metadata']['common']['fqdn'] = ''
        Chef::Config['file_cache_path'] = '/var/cache'
      end.converge(described_recipe)
    end

    it 'installs the postgresql package' do
      expect(chef_run).to install_package('postgresql')
    end

    it 'runs get_postgresql_version ruby block' do
      expect(chef_run).to nothing_ruby_block('get_postgresql_version')
    end

    it 'creates init.sql template' do
      expect(chef_run).to nothing_template("#{Chef::Config['file_cache_path']}/init.sql").with(
        source: 'init.sql.erb',
        owner: 'postgres',
        mode: 00600,
        variables: {
          db_name: 'sonar',
          db_username: 'sonar_user',
          db_userpass: 'sonar_password',
          db_rootpass: 'root_password',
        }
      )
    end

    it 'runs create-cluster execute resource' do
      str = "pg_dropcluster #{chef_run.node.run_state['postgresql_version']} main --stop; export LC_ALL='en_US.UTF-8'" \
      "     && pg_createcluster #{chef_run.node.run_state['postgresql_version']} main --start"
      expect(chef_run).to nothing_execute('create-cluster').with(
        command: str
      )
    end

    it 'runs run-postgresql-init bash resource' do
      expect(chef_run).to nothing_bash('run-postgresql-init')
    end

    it 'creates upload_pg_hba.conf template' do
      expect(chef_run).to nothing_template('upload_pg_hba.conf').with(
        source: 'pg_hba.conf.erb',
        path: "/etc/postgresql/#{chef_run.node.run_state['postgresql_version']}/main/pg_hba.conf",
        owner: 'postgres',
        mode: 00600,
        variables: {
          db_name: 'sonar',
          db_username: 'sonar_user',
        }
      )
    end

    it 'enables and starts the postgresql service' do
      expect(chef_run).to enable_service('postgresql')
      expect(chef_run).to start_service('postgresql')
    end
  end
end

describe 'sonar_acs::install_sonar' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['sonarqube']['version'] = '10.4.1' # or any version you want to test
      node.normal['metadata']['common']['storage_url'] = 'https://example.com'
      node.normal['metadata']['sonar']['login_password'] = 'admin_password'
      Chef::Config['config_file'] = '/etc/chef/config.rb'
    end.converge(described_recipe)
  end

  it 'creates a group' do
    expect(chef_run).to create_group(chef_run.node['sonarqube']['group']).with(
      system: true
    )
  end

  it 'creates a user' do
    expect(chef_run).to create_user(chef_run.node['sonarqube']['user']).with(
      gid: chef_run.node['sonarqube']['group'],
       system: true
      )
  end

  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
    end
    it 'downloads sonarqube zip file' do
      expect(chef_run).to create_remote_file(::File.join(Chef::Config[:file_cache_path], "sonarqube-#{chef_run.node['sonarqube']['version']}.zip")).with(
        source: chef_run.node['sonarqube']['source'],
        mode: 0644,
        checksum: chef_run.node['sonarqube']['checksum'],
        ignore_failure: true
      ) if chef_run.node['http_code'].include?('200')
    end
  end

  context 'When http_code is not 200' do
    before do
      stub_command(/curl.*/).and_return('404')
    end
    it 'downloads sonarqube zip file' do
      expect(chef_run).to create_remote_file(::File.join(Chef::Config[:file_cache_path], "sonarqube-#{chef_run.node['sonarqube']['version']}.zip")).with(
        source: "#{chef_run.node['metadata']['common']['storage_url']}#{chef_run.node['sonarqube']['bin_path']}",
        mode: 0644,
        checksum: chef_run.node['sonarqube']['checksum'],
        ignore_failure: true
      ) unless chef_run.node['http_code'].include?('200')
    end
  end

  it 'extracts sonarqube zip file' do
    expect(chef_run).to extract_archive_file("sonarqube-#{chef_run.node['sonarqube']['version']}.zip").with(
      path: ::File.join(Chef::Config[:file_cache_path], "sonarqube-#{chef_run.node['sonarqube']['version']}.zip"),
      destination: "#{chef_run.node['sonarqube']['home']['dir']}/sonarqube-#{chef_run.node['sonarqube']['version']}",
      owner: chef_run.node['sonarqube']['user'],
      group: chef_run.node['sonarqube']['group'],
      overwrite: true,
      strip_components: 1
    )
  end

  it 'creates sonarqube service' do
    expect(chef_run).to create_template('/etc/systemd/system/sonarqube.service').with(
      source: 'sonarqube.service.erb',
      variables: {
        service_user: chef_run.node['sonarqube']['user'],
        service_group: chef_run.node['sonarqube']['group'],
        sonar_sh: "#{chef_run.node['sonarqube']['home']['dir']}/sonarqube-#{chef_run.node['sonarqube']['version']}/bin/#{chef_run.node['sonarqube']['os_kernel']}/sonar.sh",
      },
      mode: '0755'
    )
  end

  it 'creates sonar.properties' do
    expect(chef_run).to create_template("#{chef_run.node['sonarqube']['home']['dir']}/sonarqube-#{chef_run.node['sonarqube']['version']}/conf/sonar.properties").with(
      source: 'sonar.properties.erb',
      mode: 0600
    )
  end

  it 'applies sysctl vm.max_map_count' do
    expect(chef_run).to apply_sysctl('vm.max_map_count').with(
      conf_dir: '/etc/sysctl.d',
       value: '262144'
    )
  end

  it 'applies sysctl fs.file-max' do
    expect(chef_run).to apply_sysctl('fs.file-max').with(
      conf_dir: '/etc/sysctl.d',
       value: '65536'
    )
  end

  it 'configures sonar users' do
    expect(chef_run).to configure_sonar_acs_configure_sonar_users('configure_sonar_users').with(
      retries: 10,
      retry_delay: 30,
      admin_password: chef_run.node['metadata']['sonar']['login_password']
    )
  end

  it 'creates sonar_admin_password_updated file' do
    expect(chef_run).to nothing_file('sonar_admin_password_updated').with(
      path: "#{Chef::Config['file_cache_path']}/sonar_admin_password_updated"
    )
  end

  it 'creates sonar_users_configured file' do
    expect(chef_run).to nothing_file('sonar_users_configured').with(path: "#{Chef::Config['file_cache_path']}/sonar_users_configured")
  end

  it 'enables and starts sonarqube service' do
    expect(chef_run).to enable_service('sonarqube')
    expect(chef_run).to start_service('sonarqube')
  end
end

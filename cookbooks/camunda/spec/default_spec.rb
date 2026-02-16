require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'camunda::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config.rb'
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['metadata']['camunda']['admin_password'] = 'admin_password'
      node.normal['metadata']['camunda']['manager_password'] = 'manager_password'
    end.converge(described_recipe)
  end

  it 'writes eporch2 meta data' do
    expect(chef_run).to update_eporch2_meta_data('camunda')
  end

  it 'includes the ssl recipe' do
    expect(chef_run).to include_recipe('camunda::ssl')
  end

  it 'installs required packages' do
    %w(openjdk-11-jdk git curl).each do |pkg|
      expect(chef_run).to install_package(pkg).with(timeout: 1500)
    end
  end

  it 'creates tomcat user' do
    expect(chef_run).to create_user(chef_run.node['tomcat']['user']).with(
      shell: '/bin/false'
    )
  end

  it 'creates tomcat group' do
    expect(chef_run).to create_group(chef_run.node['tomcat']['group']).with(
      members: [chef_run.node['tomcat']['user']],
      append: true
    )
  end

  it 'creates tomcat directory' do
    expect(chef_run).to create_directory(chef_run.node['tomcat']['dir']).with(
      owner: chef_run.node['tomcat']['user'],
      group: chef_run.node['tomcat']['group'],
      mode: '0755',
      recursive: true
    )
  end

  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
    end

    it 'logs standard installation' do
      expect(chef_run).to write_log('Standard installation...').with(level: :info)
    end
    
    it 'downloads Camunda' do
      expect(chef_run).to create_remote_file('/tmp/camunda.tar.gz').with(
        source: chef_run.node['camunda']['source'],
        mode: '644'
      ) if chef_run.node['http_code'].include?('200')
    end
  end

  context 'When http_code is not 200' do
    before do
      stub_command(/curl.*/).and_return('404')
    end

    it 'logs storage installation' do
      expect(chef_run).to write_log('Storage installation...').with(level: :info)
    end

    it 'downloads Camunda' do
      expect(chef_run).to create_remote_file('/tmp/camunda.tar.gz').with(
        source: chef_run.node['camunda']['source'],
        mode: '644'
      ) if chef_run.node['http_code'].include?('200')
    end
  end

  it 'unpacks Camunda' do
    expect(chef_run).to run_bash('unpack_camunda').with(
      user: chef_run.node['tomcat']['user'],
      group: chef_run.node['tomcat']['group'],
      cwd: '/tmp',
      code: /tar -xvzf camunda.tar.gz/
    )
  end

  it 'creates tomcat-users.xml template' do
    expect(chef_run).to create_template("#{chef_run.node['tomcat']['dir']}/conf/tomcat-users.xml").with(
      owner: chef_run.node['tomcat']['user'],
      group: chef_run.node['tomcat']['group'],
      mode: '0644',
      variables: {
        admin_password: chef_run.node['metadata']['camunda']['admin_password'],
        manager_password: chef_run.node['metadata']['camunda']['manager_password'],
      }
    )
  end

  it 'creates context.xml templates for manager and host-manager' do
    %w(manager host-manager).each do |webapp|
      expect(chef_run).to create_template("#{chef_run.node['tomcat']['dir']}/webapps/#{webapp}/META-INF/context.xml").with(
        owner: chef_run.node['tomcat']['user'],
        group: chef_run.node['tomcat']['group'],
        mode: '0644'
      )
    end
  end

  it 'configures tomcat systemd unit' do
    expect(chef_run).to create_systemd_unit('tomcat.service').with(
      content: {
        Unit: {
          Description: 'Tomcat',
          After: 'network.target',
        },
        Service: {
          Type: 'forking',
          User: chef_run.node['tomcat']['user'],
          WorkingDirectory: chef_run.node['tomcat']['dir'],
          Environment: [
            'JAVA_HOME=/usr/lib/jvm/java-1.11.0-openjdk-amd64',
            'JAVA_OPTS=-Djava.security.egd=file:///dev/urandom',
            "\"CATALINA_BASE=#{chef_run.node['tomcat']['dir']}\"",
            "\"CATALINA_HOME=#{chef_run.node['tomcat']['dir']}\"",
            "\"CATALINA_PID=#{chef_run.node['tomcat']['dir']}/temp/tomcat.pid\"",
            '"CATALINA_OPTS=-Xms512M -Xmx1024M -server -XX:+UseParallelGC"',
          ],
          ExecStart: "#{chef_run.node['tomcat']['dir']}/bin/startup.sh",
          ExecStop: "#{chef_run.node['tomcat']['dir']}/bin/shutdown.sh",
          RestartSec: '10',
          Restart: 'always',
        },
        Install: {
          WantedBy: 'multi-user.target',
        }
      },
      action: [:create, :enable, :start]
    )
  end
end

require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'nexus_acs::default' do
  
  context 'when the platform is debian or ubuntu' do
    let(:chef_run) do
      ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
        # Set any required attributes here
        Chef::Config['config_file'] = '/etc/chef/config.rb'
        node.normal['metadata']['common']['fqdn'] = 'example.com'
      end.converge(described_recipe)
    end

    it 'includes the ssl recipe' do
      expect(chef_run).to include_recipe('nexus_acs::ssl')
    end

    it 'installs java' do
      expect(chef_run).to install_package("openjdk-#{chef_run.node['java']['jdk_version']}-jdk")
    end

    it 'creates nexus group' do
      expect(chef_run).to create_group(chef_run.node['nexus']['group']).with(
        members: [chef_run.node['nexus']['user']],
        append:  true,
        system:  true
      )
    end

    it 'creates nexus user' do
      expect(chef_run).to create_user(chef_run.node['tomcat']['user']).with(
        shell:  '/bin/false',
        home:   chef_run.node['nexus']['home'],
        gid:    chef_run.node['nexus']['group'],
        system: true
      )
    end

    it 'creates a user_ulimit resource with specified attributes' do
      expect(chef_run).to create_user_ulimit('nexus').with(
        filehandle_limit: 65536,
        filename: 'nexus.conf'
      )
    end

    it 'creates a file with the correct content, mode, owner, and group' do
      expect(chef_run).to create_file('/etc/security/limits.d/nexus.conf').with(
        content: 'nexus - nofile 65536',
        mode: '0644',
        owner: 'root',
        group: 'root'
      )
    end

    it 'downloads a file from a remote source to the file cache path' do
      expect(chef_run).to create_remote_file("#{Chef::Config[:file_cache_path]}/nexus.tar.gz").with(
        source: chef_run.node['nexus']['download_url'],
        mode: '0644'
      )
    end

    it 'unpacks the Nexus archive and sets permissions' do
      expect(chef_run).to run_bash('unpack nexus archive').with(
        code: <<-EOH
          tar -xzvf #{Chef::Config[:file_cache_path]}/nexus.tar.gz -C #{Chef::Config[:file_cache_path]}
          mv #{Chef::Config[:file_cache_path]}/nexus-3.41.1-01 #{chef_run.node['nexus']['home']}
          mv #{Chef::Config[:file_cache_path]}/sonatype-work #{chef_run.node['nexus']['sonatype']['home']}
          chown -R #{chef_run.node['nexus']['user']}:#{chef_run.node['nexus']['user']} #{chef_run.node['nexus']['home']} #{chef_run.node['nexus']['sonatype']['home']}
        EOH
      )
    end

    it 'creates a Nexus rc file with the correct content, mode, owner, and group' do
      expect(chef_run).to create_file("#{chef_run.node['nexus']['home']}/bin/nexus.rc")
        .with(
          content: 'run_as_user="nexus"',
          mode: '0644',
          owner: 'nexus',
          group: 'nexus'
        )
    end

    it 'creates and enables the Nexus systemd service' do
      expect(chef_run).to create_systemd_unit('nexus.service')
        .with(
          content: {
            Unit: {
              Description: 'Nexus service',
              After: 'network.target',
            },
            Service: {
              Type: 'forking',
              User: chef_run.node['nexus']['user'],
              WorkingDirectory: chef_run.node['nexus']['home'],
              Environment: [],
              ExecStart: "#{chef_run.node['nexus']['home']}/bin/nexus start",
              ExecStop: "#{chef_run.node['nexus']['home']}/bin/nexus stop",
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
end

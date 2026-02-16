require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'redmine::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['metadata']['common']['storage_url'] = "http://example_storage.com"
      Chef::Config['config_file'] = '/etc/chef/config'
    end.converge(described_recipe)
  end

  it 'processes eporch data bag' do
    expect(chef_run).to update_eporch2_meta_data('redmine')
  end

  it 'makes apt update' do
    expect(chef_run).to update_apt_update('update')
  end

  it 'creates user for redmine server' do
    expect(chef_run).to create_user('redmine')
  end

  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
    end
    it 'downloads redmine' do
      expect(chef_run).to create_remote_file(chef_run.node['redmine']['tmp_file_path']).with(
        source: chef_run.node['redmine']['release_url'],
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
    it 'downloads redmine' do
      expect(chef_run).to create_remote_file(chef_run.node['redmine']['tmp_file_path']).with(
        source: chef_run.node['metadata']['common']['storage_url'] + chef_run.node['redmine']['bin_path'],
        owner: 'root',
        group: 'root',
        mode: '0755'
      ) unless chef_run.node['http_code'].include?('200')
    end
  end

  it 'unarchives file' do
    expect(chef_run).to extract_archive_file(chef_run.node['redmine']['tmp_file_path'])
  end

  it 'executes copy command' do
    expect(chef_run).to run_execute('copy config file')
  end

  it 'Changes ownership of the directory' do
    expect(chef_run).to run_execute('set ownership').with(
      command: 'chown -R redmine:redmine /opt/redmine'
    )
  end

  it 'Sets up directory permissions' do
    expect(chef_run).to run_execute('set permissions').with(
      command: 'mkdir -p tmp tmp/pdf public/plugin_assets;
  chown -R redmine:redmine files log tmp public/plugin_assets;
  chmod -R 755 files log tmp public/plugin_assets',
      cwd: "/opt/redmine/redmine-#{chef_run.node['redmine']['version']}"
    )
  end

  it 'Installs bundler' do
    expect(chef_run).to install_package('bundler')
  end

  it 'Runs bundle config and install' do
    expect(chef_run).to run_execute('bundle config set --local path \'vendor/bundle\'; bundle install; bundle exec rake generate_secret_token; RAILS_ENV=production bundle exec rake db:migrate; RAILS_ENV=production REDMINE_LANG=en bundle exec rake redmine:load_default_data; bundle exec rails server -e production -d').with(
      cwd: "/opt/redmine/redmine-#{chef_run.node['redmine']['version']}",
      user: 'redmine'
    )
  end

  it 'Includes the redmine::ssl recipe' do
    expect(chef_run).to include_recipe('redmine::ssl')
  end
end

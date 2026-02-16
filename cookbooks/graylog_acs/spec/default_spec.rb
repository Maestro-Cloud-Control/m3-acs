require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'graylog_acs::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
      Chef::Config['config_file'] = '/etc/chef/config.rb'
      node.normal['metadata']['common']['fqdn'] = ''
      node.normal['metadata']['common']['storage_url'] = 'https://example.com/'
      node.normal['metadata']['common']['fqdn'] = ''
      node.normal['corretto-java']['version'] = '11'
      node.normal['metadata']['graylog_server']['login_password'] = ''
      stub_command("getent passwd graylog").and_return('')
    end.converge(described_recipe)
  end

  it 'writes eporch2 metadata' do
    expect(chef_run).to update_eporch2_meta_data('graylog_server')
  end
  
  it 'includes recipes' do
    expect(chef_run).to include_recipe('graylog_acs::ssl')
    expect(chef_run).to include_recipe('corretto-java')
    expect(chef_run).to include_recipe('graylog_acs::install_elasticsearch')
    expect(chef_run).to include_recipe('sc-mongodb')
    expect(chef_run).to include_recipe('graylog2::authbind')
    expect(chef_run).to include_recipe('graylog2')
    expect(chef_run).to include_recipe('graylog2::server')
  end
  
  it 'sets locale' do
    expect(chef_run).to set_locale('set en_US.UTF-8 system locale').with(lang: 'en_US.UTF-8')
  end
  
  it 'creates swap file' do
    expect(chef_run).to create_swap_file('swap').with(path: '/root/swapfile', size: 2048)
  end
  
  it 'creates file' do
    expect(chef_run).to create_file('/etc/authbind/byport/!514').with(owner: 'graylog', group: 'graylog', mode: '755')
  end
  
  it 'starts service' do
    expect(chef_run).to start_service('graylog-server').with(start_command: 'service graylog-server start')
  end
  
  [
    { 'name' => 'syslog_tcp_conf', 'path' => 'syslog_tcp.json', 'source' => 'syslog_tcp.json.erb' },
    { 'name' => 'syslog_udp_conf', 'path' => 'syslog_udp.json', 'source' => 'syslog_udp.json.erb' },
    { 'name' => 'syslog_user_conf', 'path' => 'syslog_user.json', 'source' => 'syslog_user.json.erb' }
  ].each do |template|
    it "creates template #{template['name']}" do
      expect(chef_run).to create_template(template['name']).with(
        path: "/tmp/#{template['path']}",
        source: "http_request_data/#{template['source']}",
        owner: 'root',
        group: 'root',
        mode: '400',
        variables: {
          passwd: chef_run.node['metadata']['graylog_server']['eo_password']
        }
      )
    end
  end
  
  it 'configures graylog' do
    expect(chef_run).to configure_graylog_acs_configure_graylog('configure_graylog').with(
      retries: 10,
      retry_delay: 30,
      admin_password: chef_run.node['metadata']['graylog_server']['login_password']
    )
    config_graylog = chef_run.graylog_acs_configure_graylog('configure_graylog')
    expect(config_graylog).to notify('service[graylog-server]').to(:restart).immediately
    # expect(config_graylog).to notify('file[graylog-configured]').to(:create).immediately
    expect(config_graylog).not_to run_if { chef_run.node['graylod_acs']['conf_status'] == 'configured' }
  end

end

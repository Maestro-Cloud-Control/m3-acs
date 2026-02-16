require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '22.04'

describe 'wordpress::default' do
  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any rquired attributes here
      node.normal['metadata']['common']['fqdn'] = 'example.com'
      node.normal['metadata']['common']['storage_url'] = "http://example_storage.com"
      Chef::Config['config_file'] = '/etc/chef/config'
      stub_command("grep -q 'NONCE_SALT' /var/www/html/wp-config.php").and_return(false)
    end.converge(described_recipe)
  end

  it 'processes eporch data bag' do
    expect(chef_run).to update_eporch2_meta_data('wordpress')
  end

  it 'installs required packages' do
    packages = %w(
    php-bcmath
    php-curl
    php-gd
    php-imagick
    php-mbstring
    php-xml
    php-xmlrpc
    php-soap
    php-intl
    php-zip
    )
    expect(chef_run).to install_package(packages)
  end

  it 'includes the apache install recipe' do
    expect(chef_run).to include_recipe('lamp::apache')
  end

  it 'includes the php install recipe' do
    expect(chef_run).to include_recipe('lamp::php')
  end

  it 'includes the mysql install recipe' do
    expect(chef_run).to include_recipe('lamp::mysql')
  end

  it 'Includes the wordpress::ssl recipe' do
    expect(chef_run).to include_recipe('wordpress::ssl')
  end
  
  it 'enable rewrite module' do
    expect(chef_run).to enable_apache2_module('rewrite')
  end

  context 'When http_code is 200' do
    before do
      stub_command(/curl.*/).and_return('200')
    end
    it 'downloads wordpress' do
      expect(chef_run).to create_remote_file('/tmp/wordpress.tar.gz').with(
        source: chef_run.node['wordpress']['source'],
        mode: '0644'
      ) if chef_run.node['http_code'].include?('200')
    end
  end

  context 'When http_code is not 200' do
    before do
      stub_command(/curl.*/).and_return('404')
    end
    it 'downloads wordpress' do
      expect(chef_run).to create_remote_file('/tmp/wordpress.tar.gz').with(
        source: "#{chef_run.node['metadata']['common']['storage_url']}#{chef_run.node['wordpress']['bin_path']}",
        mode: '0644'
      ) unless chef_run.node['http_code'].include?('200')
    end
  end

  it 'install_wordpress' do
    if !File.exist?("#{chef_run.node['apache2']['dir']}/index.php")
      expect(chef_run).to run_bash('install_wordpress').with(
        user: 'root',
        cwd: '/tmp',
        code: 'tar -xvzf wordpress.tar.gz; ' \
        'touch /tmp/wordpress/.htaccess; ' \
        'cp /tmp/wordpress/wp-config-sample.php /tmp/wordpress/wp-config.php; ' \
        'mkdir /tmp/wordpress/wp-content/upgrade; ' \
        "rm #{chef_run.node['apache2']['dir']}/index.html; " \
        "cp -a /tmp/wordpress/. #{chef_run.node['apache2']['dir']}; " \
        "chown -R www-data:www-data #{chef_run.node['apache2']['dir']}; " \
        "find #{chef_run.node['apache2']['dir']} -type d -exec chmod 750 {} \\; ;" \
        "find #{chef_run.node['apache2']['dir']} -type f -exec chmod 640 {} \\; "
      )
    end
  end

  it 'creates wp-config.php from template' do
    expect(chef_run).to create_template("#{chef_run.node['apache2']['dir']}/wp-config.php").with(
      source: 'wp-config.php.erb',
      owner: 'www-data',
      group: 'www-data',
      mode: '0640',
      sensitive: true,
      variables: {
        DB_USER: chef_run.node['metadata']['lamp']['mysql_username'],
        DB_HOST: chef_run.node['mysql']['host'],
        DB_PASSWORD: chef_run.node['metadata']['lamp']['mysql_user_password'],
        DB_NAME: chef_run.node['metadata']['lamp']['mysql_db_name'],
      }
    )
  end

  it 'downloads wordpress salt' do
    expect(chef_run).to create_remote_file('tmp/wp-salt.txt').with(
      source: 'https://api.wordpress.org/secret-key/1.1/salt/',
      mode: '0640'
    )
  end

  it 'append_salt' do
    expect(chef_run).to run_bash('append_salt').with(
      user: 'root',
      cwd: '/tmp',
      code: "sed -i '50 r wp-salt.txt' /var/www/html/wp-config.php"
    )
  end
end

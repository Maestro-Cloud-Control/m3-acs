require 'chefspec'
require 'chefspec/berkshelf'

describe 'corretto-java::default' do
  context 'when the platform is debian or ubuntu' do
    let(:chef_run) do
      ChefSpec::ServerRunner.new(platform: 'ubuntu', version: '20.04').converge(described_recipe)
    end

    it 'downloads the package' do
      expect(chef_run).to create_remote_file("download_aws_corretto_#{chef_run.node['corretto-java']['version']}").with(
        source: chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['download_url'],
        path: "#{chef_run.node['corretto-java']['tmp_folder']}/#{chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['package_name']}",
        mode: 0644,
        checksum: chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['package_checksum']
      )
    end

    it 'installs java-common' do
      expect(chef_run).to install_package('java-common')
    end

    it 'installs the dpkg package' do
      expect(chef_run).to install_dpkg_package(chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['package_name']).with(
        source: "#{chef_run.node['corretto-java']['tmp_folder']}/#{chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['package_name']}"
      )
    end
  end

  context 'when the platform is redhat, centos, fedora, or oracle' do
    let(:chef_run) do
      ChefSpec::ServerRunner.new(platform: 'centos', version: '7.8.2003').converge(described_recipe)
    end

    it 'downloads the package' do
      expect(chef_run).to create_remote_file("download_aws_corretto_#{chef_run.node['corretto-java']['version']}").with(
        source: chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['download_url'],
        path: "#{chef_run.node['corretto-java']['tmp_folder']}/#{chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['package_name']}",
        mode: 0644,
        checksum: chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['package_checksum']
      )
    end

    it 'installs the rpm package' do
      expect(chef_run).to install_rpm_package(chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['package_name']).with(
        source: "#{chef_run.node['corretto-java']['tmp_folder']}/#{chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['package_name']}"
      )
    end
  end

  context 'when the platform is windows' do
    let(:chef_run) do
      ChefSpec::ServerRunner.new(platform: 'windows', version: '10').converge(described_recipe)
    end

    it 'downloads the package' do
      expect(chef_run).to create_remote_file("download_aws_corretto_#{chef_run.node['corretto-java']['version']}").with(
        source: chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['download_url'],
        path: "#{chef_run.node['corretto-java']['tmp_folder']}/#{chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['package_name']}",
        mode: 0644,
        checksum: chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['package_checksum']
      )
    end

    it 'installs the windows package' do
      expect(chef_run).to install_windows_package(chef_run.node['corretto-java'][chef_run.node['corretto-java']['version']]['package_name'])
    end

    it 'adds to the path' do
      expect(chef_run).to add_windows_path('%JAVA_HOME%\\bin')
    end
  end
end

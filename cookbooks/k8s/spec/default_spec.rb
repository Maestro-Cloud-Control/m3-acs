require 'chefspec'
require 'chefspec/berkshelf'

platform = 'ubuntu'
version = '20.04'

describe 'k8s::ceph_monitor' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
        node.normal['metadata']['ceph']['network_cidr'] = '192.168.0.0/24'
        node.normal['metadata']['ceph']['fsid'] = '1'
        node.normal['ipaddress'] = '192.168.0.1'
        node.normal['hostname'] = 'ceph'
    end.converge(described_recipe)
  end

  it 'installs ceph package' do
    expect(chef_run).to install_package('ceph')
  end

  it 'creates cepf.conf template' do
    expect(chef_run).to create_template('/etc/ceph/ceph.conf').with(
      source: 'ceph/ceph.conf.erb',
      owner: 'root',
      group: 'root',
      mode: '0755',
      variables: {
        ceph_network_cidr: chef_run.node['metadata']['ceph']['network_cidr'],
        ceph_fsid:         chef_run.node['metadata']['ceph']['fsid'],
        ip:                chef_run.node['ipaddress'],
        hostname:          chef_run.node['hostname'],
      }
    )
  end

   it 'create ceph keyring' do
    expect(chef_run).to run_bash('create ceph keyring').with(
      code: <<-EOH
    ceph-authtool --create-keyring /etc/ceph/ceph.mon.keyring --gen-key -n mon. --cap mon 'allow *'
    ceph-authtool --create-keyring /etc/ceph/ceph.client.admin.keyring --gen-key -n client.admin --cap mon 'allow *' --cap osd 'allow *' --cap mds 'allow *' --cap mgr 'allow *' 
    ceph-authtool --create-keyring /var/lib/ceph/bootstrap-osd/ceph.keyring --gen-key -n client.bootstrap-osd --cap mon 'profile bootstrap-osd' --cap mgr 'allow r' 
    ceph-authtool /etc/ceph/ceph.mon.keyring --import-keyring /etc/ceph/ceph.client.admin.keyring 
    ceph-authtool /etc/ceph/ceph.mon.keyring --import-keyring /var/lib/ceph/bootstrap-osd/ceph.keyring
    EOH
    )
  end

end

describe 'k8s::ceph_node' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
        node.normal['metadata']['ceph']['client_admin_keyring'] = 'client_admin_keyring_content'
        node.normal['metadata']['ceph']['keyring'] = 'keyring_content'
    end.converge(described_recipe)
  end

  it 'installs ceph package' do
    expect(chef_run).to install_package('ceph')
  end


  it "creates files" do
    [
      { 'path' => '/etc/ceph/ceph.client.admin.keyring', 'content' => chef_run.node['metadata']['ceph']['client_admin_keyring'] },
      { 'path' => '/var/lib/ceph/bootstrap-osd/ceph.keyring', 'content' => chef_run.node['metadata']['ceph']['keyring'] }
    ].each do |file|
      expect(chef_run).to create_file(file['path']).with(
        content: "#{file['content']}",
        mode:    '0755',
        owner:   'ceph',
        group:   'ceph',
      )
    end
  end

  it 'run RKE2 installer' do
    expect(chef_run).to run_bash('run RKE2 installer').with(
      code: <<-EOH
    chown ceph. /etc/ceph/ceph.* /var/lib/ceph/bootstrap-osd/*;
    parted --script /dev/sdb 'mklabel gpt'; \
    parted --script /dev/sdb "mkpart primary 0% 100%"; \
    ceph-volume lvm create --data /dev/sdb1
    EOH
    )
  end

end

describe 'k8s::k8s_master' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

  it 'run RKE2 installer' do
    expect(chef_run).to run_bash('run RKE2 installer').with(
      code:  <<-EOH
    curl -sfL https://get.rke2.io | sh
    EOH
    )
  end

  it 'enables and starts rke2-server' do
    expect(chef_run).to enable_service('rke2-server').with(
      supports: {
        restart: true,
        reload: true,
        status: true,
      }
    )
    expect(chef_run).to start_service('rke2-server')
  end

  it 'read node token from file and set it as normal attribut' do
    if File.exist?('/var/lib/rancher/rke2/server/node-token')
      expect(chef_run).to run_ruby_block('read node token from file and set it as normal attribut').with(
        chef_run.node.normal['k8s']['node']['token'] = File.read('/var/lib/rancher/rke2/server/node-token'),
        ENV['KUBECONFIG'] = '/etc/rancher/rke2/rke2.yaml'
    )
    end
  end

end

describe 'k8s::k8s_node' do

  let(:chef_run) do
    ChefSpec::SoloRunner.new(platform: platform, version: version) do |node|
      # Set any required attributes here
    end.converge(described_recipe)
  end

#   it 'sleep for 240 seconds ruby block' do
#     expect(chef_run).to run_ruby_block('sleep for 240 seconds').with(
#       sleep 240
#     )
#   end

# nodes = search(:node, 'role:k8s_master')

# # Iterate through the search results
# nodes.each do |node|
#   # Access node attributes
#   fqdn = node['fqdn']
#   Chef::Log.info("fqdn: #{fqdn}")

#   token = node['k8s']['node']['token']
#   Chef::Log.info("token: #{token}")

#   if token.empty?
#     Chef::Log.debug('TOKEN is empty')
#   else
#     bash 'run RKE2 agent installer' do
#       code <<-EOH
#         curl -sfL https://get.rke2.io | INSTALL_RKE2_TYPE="agent" sh -
#       EOH
#       action :run
#     end
  
#     directory '/etc/rancher/rke2/' do
#       owner 'root'
#       group 'root'
#       mode '0755'
#       action :create
#       recursive true
#     end
    
#     template "/etc/rancher/rke2/config.yaml" do
#       source "node/config.yaml.erb"
#       owner 'root'
#       group 'root'
#       mode '0755'
#       variables(
#           node_token: token,
#           k8s_master_fqdn: fqdn
#         )
#       action :create_if_missing
#       # sensitive true
#     end
  
#     service 'rke2-agent' do
#       supports restart: true, reload: true, status: true
#       action [:enable, :start]
#     end
#   end 

end


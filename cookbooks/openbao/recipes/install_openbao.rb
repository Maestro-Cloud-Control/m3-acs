case node['platform_family']
when 'debian'
  package %w(lsb-release wget curl) do
    action :install
  end
  
  execute 'download_openbao' do
    command "wget https://github.com/openbao/openbao/releases/download/v#{node['openbao']['version']}/bao_#{node['openbao']['version']}_linux_amd64.deb"
    not_if { File.exist?('/etc/cinc/.openbao_installed') }
  end

  execute 'install_openbao' do
    command "sudo dpkg -i bao_#{node['openbao']['version']}_linux_amd64.deb"
    not_if { File.exist?('/etc/cinc/.openbao_installed')}
  end

  execute 'apt_install' do
    command 'sudo apt-get install -f'
    not_if { File.exist?('/etc/cinc/.openbao_installed')}
  end

  file '/etc/cinc/.openbao_installed' do
    content "OpenBao initialized at #{Time.now}\n"
    owner 'root'
    group 'root'
    mode '0644'
    action :create_if_missing
  end
end
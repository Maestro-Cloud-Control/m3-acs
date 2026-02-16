#
# Cookbook:: redis
# Recipe:: install_dependencies
#
# Copyright:: 2025, All Rights Reserved.

case node['platform_family']
when 'debian'
  package %w(lsb-release curl gpg) do
    action :install
  end
  
  execute 'add_redis_gpg_key' do
    command 'curl -fsSL https://packages.redis.io/gpg | sudo gpg --dearmor -o /usr/share/keyrings/redis-archive-keyring.gpg'
    not_if { File.exist?('/usr/share/keyrings/redis-archive-keyring.gpg') }
  end

  file '/usr/share/keyrings/redis-archive-keyring.gpg' do
    mode '0644'
  end

  execute 'add_redis_repository' do
    command "echo \"deb [signed-by=/usr/share/keyrings/redis-archive-keyring.gpg] https://packages.redis.io/deb $(lsb_release -cs) main\" | sudo tee /etc/apt/sources.list.d/redis.list"
    not_if { File.exist?('/etc/apt/sources.list.d/redis.list') }
  end

  execute 'apt_update' do
    command 'sudo apt-get update'
  end

  execute 'install_redis_packages' do
    command "apt-get install -y redis-server=#{node['redis']['version']} redis=#{node['redis']['version']} redis-tools=#{node['redis']['version']}"
    not_if "dpkg -l | grep redis-server | grep #{node['redis']['version']}"
  end

when 'rhel', 'fedora'
  yum_repository 'redis' do
    description 'Redis Repository'
    baseurl node['redis']['repourl']
    gpgkey 'https://packages.redis.io/gpg'
    gpgcheck true
    enabled true
    action :create
  end

  case node['platform_version']
  when /^8\./
    execute 'install_redis_packages_rhel8' do
      command <<-EOF
        yum module enable -y redis:6
        yum install -y redis
      EOF
      not_if "which redis-server"
    end
  when /^9\./
    execute 'install_redis_packages_rhel9' do
      command <<-EOF
        yum module enable -y redis:7
        yum install -y redis
      EOF
      not_if "which redis-server"
    end
  else
    execute 'install_redis_packages' do
      command <<-EOF
        yum module enable -y redis:7
        yum install -y redis
      EOF
      not_if "which redis-server"
    end
  end
end

cookbook_file "/usr/local/bin/redis-cli" do
  source 'redis-cli'
  owner 'root'
  group 'root'
  mode '0755'
  action :create
end
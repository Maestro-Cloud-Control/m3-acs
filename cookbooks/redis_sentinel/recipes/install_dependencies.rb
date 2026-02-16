#
# Cookbook:: redis_sentinel
# Recipe:: install_deps
#
# Copyright:: 2025, The Authors, All Rights Reserved.
# Redis Install Dependencies Configuration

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

# when 'rhel', 'fedora'
#   execute 'yum_update' do
#     command 'yum -y update'
#     action :run
#   end
end

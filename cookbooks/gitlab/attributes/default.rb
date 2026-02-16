case node['platform_family']
when 'debian', 'ubuntu'
  default['gitlab']['script_url'] = 'https://packages.gitlab.com/install/repositories/gitlab/gitlab-ce/script.deb.sh'
when 'rhel'
  default['gitlab']['script_url'] = 'https://packages.gitlab.com/install/repositories/gitlab/gitlab-ce/script.rpm.sh'
end

default['gitlab']['data_dir'] = '/var/opt/gitlab'
default['gitlab']['add_data_volume_device'] = "/dev/nvme1n1"

case node['platform_family']
when 'rhel', 'fedora'
  default['postgresql']['yum_repo_url'] = 'https://download.postgresql.org/pub/repos/yum/14/redhat/rhel-$releasever-$basearch'
  default['postgresql']['yum_gpgkey_url'] = 'https://download.postgresql.org/pub/repos/yum/keys/PGDG-RPM-GPG-KEY-RHEL'
  default['postgresql']['data_dir'] = '/var/lib/pgsql/14/data'
  default['postgresql']['service_name'] = 'postgresql-14'
  case node['platform_version'].split('.').first
  when '8'
    default['postgresql']['libicu_path'] = '/tmp/libicu-rhel8.rpm'
    default['postgresql']['libicu_url'] = 'https://rpmfind.net/linux/almalinux/8/BaseOS/x86_64/os/Packages/libicu-60.3-2.el8_1.x86_64.rpm'
  when '9'
    default['postgresql']['libicu_path'] = '/tmp/libicu-rhel9.rpm'
    default['postgresql']['libicu_url'] = 'https://rpmfind.net/linux/almalinux/9/BaseOS/x86_64/os/Packages/libicu-67.1-9.el9.x86_64.rpm'
  end
when 'debian', 'ubuntu'
  default['postgresql']['data_dir'] = '/var/lib/pgsql/14/data'
  default['postgresql']['service_name'] = 'postgresql@14-main'
end
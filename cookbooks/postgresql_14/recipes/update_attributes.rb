version = node['metadata']['postgresql']['postgresql_version'] || '14'
node.override['postgresql']['version'] = version

if node['metadata']['postgresql']['enable_audit'] == 'true'
  node.override['postgresql']['pgaudit']['enabled'] = true
end

case node['platform_family']
when 'debian', 'ubuntu'
  node.override['postgresql']['pgsql_dir'] = '/var/lib/postgresql'
  node.override['postgresql']['data_dir'] = "/var/lib/postgresql/#{version}/main"
  node.override['postgresql']['conf_dir'] = "/var/lib/postgresql/#{version}/main"
  node.override['postgresql']['service_name'] = "postgresql@#{version}-main"
  node.override['postgresql']['bin_dir'] = "/usr/lib/postgresql/#{version}/bin"
  node.override['postgresql']['pid_path'] = "/run/postgresql/#{version}-main.pid"
when 'rhel', 'fedora'
  node.override['postgresql']['pgsql_dir'] = '/var/lib/pgsql'
  node.override['postgresql']['data_dir'] = "/var/lib/pgsql/#{version}/data"
  node.override['postgresql']['conf_dir'] = "/var/lib/pgsql/#{version}/data"
  node.override['postgresql']['service_name'] = "postgresql-#{version}"
  node.override['postgresql']['bin_dir'] = "/usr/pgsql-#{version}/bin"
  node.override['postgresql']['pid_path'] = "/var/lib/pgsql/#{version}/data/postmaster.pid"

  case node['platform_version'].split('.').first
  when "8"
    node.override['postgresql']['libicu_url'] = 'https://rpmfind.net/linux/almalinux/8/BaseOS/x86_64/os/Packages/libicu-60.3-2.el8_1.x86_64.rpm'
  when "9"
    node.override['postgresql']['libicu_url'] = 'https://rpmfind.net/linux/almalinux/9/BaseOS/x86_64/os/Packages/libicu-67.1-10.el9_6.x86_64.rpm'
  end
  node.override['postgresql']['libicu_path'] = '/tmp/libicu.rpm'
end
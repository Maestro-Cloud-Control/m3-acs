case node['platform_family']
when 'rhel', 'fedora'
  package ['pdns', 'pdns-backend-postgresql', 'pdns-recursor'] do
    action :install
  end
when 'debian', 'ubuntu'
  package ['pdns-server', 'pdns-backend-pgsql', 'pdns-recursor'] do
    action :install
  end
end

Chef::Log.info('PowerDNS server installation completed.')

# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['powerdns']['monitoring_server']
node.force_override['monitoring']['service_agent_name'] = "postgresql"
node.normal['monitoring']['ssl_enabled'] = true

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'

# Configure Filebeat for PostgreSQL logs
template '/etc/filebeat/modules.d/postgresql.yml' do
  source 'modules/filebeat/postgresql.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0600'
  sensitive true
  variables(
    log_paths: ['/var/log/postgresql/postgresql*.log']
  )
  notifies :restart, 'service[filebeat]', :delayed
end

# Generate secure password for metricbeat PostgreSQL user if not already set
unless node['monitoring']['metricbeat_db_password']
  metricbeat_password = SecureRandom.alphanumeric(12)
  node.normal['monitoring']['metricbeat_db_password'] = metricbeat_password
end

# Enable PostgreSQL module for Metricbeat
execute 'enable metricbeat redis module' do
  command 'metricbeat modules enable postgresql'
  not_if "metricbeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w postgresql"
end

# Create metricbeat database
execute 'Create metricbeat database' do
  command "#{node['postgresql']['bin_dir']}/psql -c \"CREATE DATABASE metricbeat;\""
  user node['postgresql']['user']
  sensitive true
  not_if "#{node['postgresql']['bin_dir']}/psql -t -c \"SELECT 1 FROM pg_database WHERE datname='metricbeat'\" | grep -q 1", :user => node['postgresql']['user'], :environment => {'PGDATA' => node['postgresql']['data_dir']}
end

# Create metricbeat PostgreSQL user with monitoring permissions
execute 'Create metricbeat user' do
  command "#{node['postgresql']['bin_dir']}/psql -c \"CREATE USER metricbeat WITH PASSWORD '#{node['monitoring']['metricbeat_db_password']}';\""
  user node['postgresql']['user']
  sensitive true
  not_if "#{node['postgresql']['bin_dir']}/psql -t -c \"SELECT 1 FROM pg_roles WHERE rolname='metricbeat'\" | grep -q 1", :user => node['postgresql']['user'], :environment => {'PGDATA' => node['postgresql']['data_dir']}
end

# Grant necessary permissions for metricbeat user
execute 'Grant monitoring permissions to metricbeat user' do
  command <<-EOH
    #{node['postgresql']['bin_dir']}/psql -c "CREATE EXTENSION IF NOT EXISTS pg_stat_statements;"
    #{node['postgresql']['bin_dir']}/psql -c "GRANT pg_monitor TO metricbeat;"
    #{node['postgresql']['bin_dir']}/psql -c "GRANT SELECT ON pg_stat_database TO metricbeat;"
    #{node['postgresql']['bin_dir']}/psql -c "GRANT SELECT ON pg_stat_bgwriter TO metricbeat;"
    #{node['postgresql']['bin_dir']}/psql -c "GRANT SELECT ON pg_stat_activity TO metricbeat;"
    #{node['postgresql']['bin_dir']}/psql -c "GRANT SELECT ON pg_stat_statements TO metricbeat;"
    touch /tmp/metricbeat_db_configured
  EOH
  user node['postgresql']['user']
  sensitive true
  not_if { ::File.exist?('/tmp/metricbeat_db_configured') }
  only_if "#{node['postgresql']['bin_dir']}/psql -t -c \"SELECT 1 FROM pg_roles WHERE rolname='metricbeat'\" | grep -q 1", :user => node['postgresql']['user'], :environment => {'PGDATA' => node['postgresql']['data_dir']}
end

# Configure Metricbeat for PostgreSQL metrics
template '/etc/metricbeat/modules.d/postgresql.yml' do
  source 'modules/metricbeat/postgresql.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0600'
  sensitive true
  variables(
    metricsets: ['database', 'bgwriter', 'activity', 'statement'],
    db_hosts: ["postgres://localhost:5432?sslmode=disable"],
    postgres_user: 'metricbeat',
    postgres_password: lazy { node['monitoring']['metricbeat_db_password'] }
  )
  notifies :restart, 'service[metricbeat]', :delayed
end
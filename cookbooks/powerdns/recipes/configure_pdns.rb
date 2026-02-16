configure_ssl = node['metadata']['powerdns']['configure_ssl'] == 'true'
domain = node['metadata']['powerdns']['domain']
db_password = node['metadata']['powerdns']['db_password']

# Create PowerDNS database and user
execute 'Create PowerDNS database and user' do
  user 'postgres'
  command <<-EOF
    psql -c "CREATE DATABASE #{node['powerdns']['db_name']};"
    psql -c "CREATE USER #{node['powerdns']['db_user']} WITH PASSWORD '#{db_password}';"
    psql -c "GRANT ALL PRIVILEGES ON DATABASE #{node['powerdns']['db_name']} TO #{node['powerdns']['db_user']};"
  EOF
  not_if "psql -c '\\l' | grep #{node['powerdns']['db_name']}", user: 'postgres'
end

# Initialize PowerDNS schema
execute 'Initialize PowerDNS schema' do
  user 'postgres'
  command <<-EOF
    psql -d #{node['powerdns']['db_name']} << 'SQL'
    CREATE TABLE domains (
      id                    SERIAL PRIMARY KEY,
      name                  VARCHAR(255) NOT NULL UNIQUE,
      master                VARCHAR(128) DEFAULT NULL,
      last_check            INT DEFAULT NULL,
      type                  VARCHAR(6) NOT NULL,
      notified_serial       INT DEFAULT NULL,
      account               VARCHAR(40) DEFAULT NULL
    );
    CREATE INDEX name_index ON domains(name);

    CREATE TABLE records (
      id                    SERIAL PRIMARY KEY,
      domain_id             INT DEFAULT NULL,
      name                  VARCHAR(255) DEFAULT NULL,
      type                  VARCHAR(10) DEFAULT NULL,
      content               VARCHAR(65535) DEFAULT NULL,
      ttl                   INT DEFAULT NULL,
      prio                  INT DEFAULT NULL,
      disabled              BOOL DEFAULT FALSE,
      ordername             VARCHAR(255),
      auth                  BOOL DEFAULT TRUE,
      CONSTRAINT domain_exists
        FOREIGN KEY(domain_id) REFERENCES domains(id)
        ON DELETE CASCADE
    );
    CREATE INDEX rec_name_index ON records(name);
    CREATE INDEX nametype_index ON records(name,type);
    CREATE INDEX domain_id ON records(domain_id);
    CREATE INDEX orderindex ON records(ordername);

    CREATE TABLE supermasters (
      ip                    INET NOT NULL,
      nameserver            VARCHAR(255) NOT NULL,
      account               VARCHAR(40) NOT NULL,
      PRIMARY KEY(ip, nameserver)
    );

    CREATE TABLE comments (
      id                    SERIAL PRIMARY KEY,
      domain_id             INT NOT NULL,
      name                  VARCHAR(255) NOT NULL,
      type                  VARCHAR(10) NOT NULL,
      modified_at           INT NOT NULL,
      account               VARCHAR(40) DEFAULT NULL,
      comment               VARCHAR(65535) NOT NULL,
      CONSTRAINT domain_exists
        FOREIGN KEY(domain_id) REFERENCES domains(id)
        ON DELETE CASCADE
    );
    CREATE INDEX comments_domain_id_idx ON comments (domain_id);
    CREATE INDEX comments_name_type_idx ON comments (name, type);
    CREATE INDEX comments_order_idx ON comments (domain_id, modified_at);

    CREATE TABLE domainmetadata (
      id                    SERIAL PRIMARY KEY,
      domain_id             INT REFERENCES domains(id) ON DELETE CASCADE,
      kind                  VARCHAR(32),
      content               TEXT
    );
    CREATE INDEX domainidmetaindex ON domainmetadata(domain_id);

    CREATE TABLE cryptokeys (
      id                    SERIAL PRIMARY KEY,
      domain_id             INT REFERENCES domains(id) ON DELETE CASCADE,
      flags                 INT NOT NULL,
      active                BOOL,
      published             BOOL DEFAULT TRUE,
      content               TEXT
    );
    CREATE INDEX domainidindex ON cryptokeys(domain_id);

    CREATE TABLE tsigkeys (
      id                    SERIAL PRIMARY KEY,
      name                  VARCHAR(255) UNIQUE,
      algorithm             VARCHAR(50),
      secret                VARCHAR(255)
    );
    CREATE INDEX namealgoindex ON tsigkeys(name, algorithm);

    GRANT ALL ON domains TO #{node['powerdns']['db_user']};
    GRANT ALL ON domains_id_seq TO #{node['powerdns']['db_user']};
    GRANT ALL ON records TO #{node['powerdns']['db_user']};
    GRANT ALL ON records_id_seq TO #{node['powerdns']['db_user']};
    GRANT ALL ON supermasters TO #{node['powerdns']['db_user']};
    GRANT ALL ON comments TO #{node['powerdns']['db_user']};
    GRANT ALL ON comments_id_seq TO #{node['powerdns']['db_user']};
    GRANT ALL ON domainmetadata TO #{node['powerdns']['db_user']};
    GRANT ALL ON domainmetadata_id_seq TO #{node['powerdns']['db_user']};
    GRANT ALL ON cryptokeys TO #{node['powerdns']['db_user']};
    GRANT ALL ON cryptokeys_id_seq TO #{node['powerdns']['db_user']};
    GRANT ALL ON tsigkeys TO #{node['powerdns']['db_user']};
    GRANT ALL ON tsigkeys_id_seq TO #{node['powerdns']['db_user']};
SQL
  EOF
  not_if "psql -d #{node['powerdns']['db_name']} -c '\\dt' | grep domains", user: 'postgres'
end

# Create PowerDNS configuration directory
directory "#{node['powerdns']['config_dir']}/pdns.d" do
  owner 'root'
  group 'root'
  mode '0755'
  recursive true
  action :create
end

# Configure PostgreSQL backend
template "#{node['powerdns']['config_dir']}/pdns.d/gpgsql.conf" do
  source 'gpgsql.conf.erb'
  owner 'pdns'
  group 'pdns'
  mode '0640'
  sensitive true
  variables(
    db_host: node['powerdns']['db_host'],
    db_port: node['powerdns']['db_port'],
    db_name: node['powerdns']['db_name'],
    db_user: node['powerdns']['db_user'],
    db_password: db_password
  )
  notifies :restart, "service[#{node['powerdns']['service_name']}]", :delayed
end

# Configure PowerDNS main configuration (will be overridden by recursor recipe if recursor is enabled)
template "#{node['powerdns']['config_dir']}/pdns.conf" do
  source 'pdns.conf.erb'
  owner 'pdns'
  group 'pdns'
  mode '0640'
  sensitive true
  variables(
    api_key: node['metadata']['powerdns']['api_key'],
    webserver_enabled: node['powerdns']['webserver_enabled'],
    webserver_port: node['powerdns']['webserver_port'],
    webserver_address: node['powerdns']['webserver_address'],
    webserver_allow_from: node['powerdns']['webserver_allow_from']
  )
  notifies :restart, "service[#{node['powerdns']['service_name']}]", :delayed
  not_if { ::File.exist?("#{node['powerdns']['config_dir']}/pdns.conf.chef_managed") }
end

# Create marker file to allow manual editing
file "#{node['powerdns']['config_dir']}/pdns.conf.chef_managed" do
  content "# This file marks pdns.conf as manually managed.\n# Delete this file to allow Chef to manage pdns.conf again.\n"
  owner 'root'
  group 'root'
  mode '0644'
  action :create_if_missing
end

# Update /etc/hosts
execute 'Remove domain entries from hosts' do
  command "sed -i '/\\.#{domain}$/d' /etc/hosts"
  action :run
end

execute 'Add PowerDNS hosts entries' do
  command <<-EOF
    echo '#{node['ipaddress']}\tpowerdns.#{domain}' >> /etc/hosts
    echo '#{node['ipaddress']}\tpowerdns.internal.#{domain}' >> /etc/hosts
  EOF
end

# Configure firewall for RHEL
if node['platform_family'] == 'rhel'

  # Allow pdns to bind to port 5300
  execute 'Add SELinux port for pdns' do
    command 'semanage port -a -t dns_port_t -p tcp 5300 || semanage port -m -t dns_port_t -p tcp 5300'
    action :run
    not_if 'semanage port -l | grep dns_port_t | grep -w 5300'
  end

  execute 'Open PowerDNS ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=53/tcp
    firewall-cmd --permanent --add-port=53/udp
    firewall-cmd --permanent --add-port=5300/tcp
    firewall-cmd --permanent --add-port=#{node['powerdns']['webserver_port']}/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end

# Enable and start PowerDNS service
service node['powerdns']['service_name'] do
  action [:enable, :start]
end

node.normal['powerdns']['configured'] = 'true'
node.save

Chef::Log.info('PowerDNS configuration completed.')

# Create recursor configuration directory
directory "#{node['powerdns']['recursor_config_dir']}/recursor.d" do
  owner 'root'
  group 'root'
  mode '0755'
  recursive true
  action :create
end

log "#{node['metadata']['powerdns']}" do
  level :info
end

# Configure PowerDNS Recursor
template "#{node['powerdns']['recursor_config_dir']}/recursor.conf" do
  source 'recursor.conf.erb'
  owner 'pdns'
  group 'pdns'
  mode '0640'
  sensitive true
  variables(
    domain: domain,
    external_dns_servers: node['metadata']['powerdns']['external_dns_servers']
  )
  notifies :restart, "service[#{node['powerdns']['recursor_service_name']}]", :delayed
  not_if { ::File.exist?("#{node['powerdns']['recursor_config_dir']}/recursor.conf.chef_managed") }
end

# Create marker file to allow manual editing
file "#{node['powerdns']['recursor_config_dir']}/recursor.conf.chef_managed" do
  content "# This file marks recursor.conf as manually managed.\n# Delete this file to allow Chef to manage recursor.conf again.\n"
  owner 'root'
  group 'root'
  mode '0644'
  action :create_if_missing
end

service "systemd-resolved" do
  action [:stop, :disable]
  only_if { `systemctl is-active systemd-resolved`.chomp == 'active' }
end

# Enable and start PowerDNS Recursor service
service node['powerdns']['recursor_service_name'] do
  action [:enable, :start]
end

node.normal['powerdns']['recursor_configured'] = 'true'
node.save

Chef::Log.info('PowerDNS Recursor configuration completed.')
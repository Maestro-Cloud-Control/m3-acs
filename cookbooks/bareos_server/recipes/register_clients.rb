execute 'bconsole reload' do
  command 'echo reload | bconsole'
  action :nothing
end

# ── Compile-time search ───────────────────────────────────────────────────────
# Performing the search HERE (recipe scope = compile time) means the results
# are available immediately when Chef builds the resource collection, so
# templates are created/deleted in the very same run — not the next one.
# ─────────────────────────────────────────────────────────────────────────────
require 'chef/search/query'
require 'fileutils'

current_server_name = if ::File.exist?('/etc/bareos/server_name')
                        ::File.read('/etc/bareos/server_name').strip
                      else
                        node['backup']['server_name'] || node['name']
                      end

Chef::Log.info("Bareos: searching clients for server '#{current_server_name}'")

_search_results = begin
  Chef::Search::Query.new
    .search(:node, "backup_client:true AND backup_server_name:#{current_server_name}")
    .first || []
rescue => e
  Chef::Log.warn("Bareos: Chef search failed — #{e.message}")
  []
end

# Build a flat hash  client_id => { ipaddress, password, role }
current_clients = _search_results.each_with_object({}) do |client_node, h|
  h[client_node.name] = {
    'ipaddress' => client_node['ipaddress'],
    'password'  => client_node['backup']['password'],
    'role'      => client_node['backup']['role'] || 'default',
    'fqdn'      => client_node['backup']['fqdn'] || client_node['ipaddress'] 
  }
end

Chef::Log.info("Bareos: found #{current_clients.size} client(s): #{current_clients.keys.join(', ')}")

# ── Determine obsolete clients from disk ─────────────────────────────────────
bareos_dir = '/etc/bareos/bareos-dir.d'
client_dir = "#{bareos_dir}/client"
job_dir    = "#{bareos_dir}/job"

existing_client_ids = ::Dir.exist?(client_dir) ?
  ::Dir.glob("#{client_dir}/*.conf").map { |f| ::File.basename(f, '.conf') }.reject { |f| f == 'bareos-fd' } :
  []

obsolete_ids = existing_client_ids - current_clients.keys
Chef::Log.info("Bareos: obsolete clients to remove: #{obsolete_ids.join(', ')}") if obsolete_ids.any?

# ── Delete obsolete client + all associated job configs ───────────────────────
obsolete_ids.each do |client_id|
  # client definition
  file "#{client_dir}/#{client_id}.conf" do
    action :delete
    notifies :run, 'execute[bconsole reload]', :delayed
  end

  # backup + restore jobs  (pattern: <role>-<client_id>-<backup|restore>.conf)
  ::Dir.glob("#{job_dir}/*-#{client_id}-*.conf").each do |job_file|
    file job_file do
      action :delete
      notifies :run, 'execute[bconsole reload]', :delayed
    end
  end
end

# ── Create / update configs for active clients ────────────────────────────────
if current_clients.empty?
  Chef::Log.info('Bareos: no backup clients registered.')
else
  current_clients.each do |client_id, client_data|
    client_fqdn = client_data['ipaddress']
    password    = client_data['password']
    role_name   = client_data['role']
    fqdn        = client_data['fqdn']
    client_name = client_data['fqdn'] || client_id

    log "Processing client '#{client_id}' (role: #{role_name}, address: #{client_fqdn}, fqdn: #{fqdn})"
    template "#{client_dir}/#{client_name}.conf" do
      source 'client-fd.conf.erb'
      owner     'bareos'
      group     'bareos'
      mode      '0600'
      sensitive true
      variables(
        client_name: client_name,
        address:   client_fqdn,
        password:  password,
        fqdn:      fqdn
      )
      notifies :run, 'execute[bconsole reload]', :delayed
    end

    template "#{job_dir}/#{role_name}-#{client_name}-backup.conf" do
      source 'backup-job.conf.erb'
      owner  'bareos'
      group  'bareos'
      mode   '0600'
      variables(
        client_name: client_name,
        role_name: role_name
      )
      notifies :run, 'execute[bconsole reload]', :delayed
    end

    template "#{job_dir}/#{role_name}-#{client_name}-restore.conf" do
      source 'restore-job.conf.erb'
      owner  'bareos'
      group  'bareos'
      mode   '0600'
      variables(
        client_name: client_name,
        role_name: role_name
      )
      notifies :run, 'execute[bconsole reload]', :delayed
    end
  end
end

# Persist registered clients to node attributes for visibility / auditing
ruby_block 'Save registered clients to node' do
  block do
    node.normal['backup']['registered_clients'] = current_clients
    node.save
  end
  action :run
end

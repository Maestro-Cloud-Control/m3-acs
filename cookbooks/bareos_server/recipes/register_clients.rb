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
require 'json'
require 'set'
require 'time'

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

# Build discovered clients keyed by stable Chef node id
discovered_clients = _search_results.each_with_object({}) do |client_node, h|
  node_id = client_node.name
  h[node_id] = {
    'ipaddress' => client_node['ipaddress'],
    'password'  => client_node['backup']['password'],
    'role'      => client_node['backup']['role'] || 'default',
    'fqdn'      => client_node['backup']['fqdn'] || client_node['ipaddress'],
    'base_name' => client_node['backup']['fqdn'] || client_node['ipaddress'] || node_id
  }
end

alias_map_file = '/etc/bareos/client_name_map.json'
client_aliases = begin
  if ::File.exist?(alias_map_file)
    parsed = JSON.parse(::File.read(alias_map_file))
    parsed.is_a?(Hash) ? parsed : {}
  else
    {}
  end
rescue => e
  Chef::Log.warn("Bareos: failed to parse #{alias_map_file} — #{e.message}. Using empty alias map.")
  {}
end

# Keep previously allocated names stable and allocate suffixes for duplicates.
used_names = client_aliases.values.map { |v| v['client_name'] }.compact.to_set

discovered_clients.keys.sort.each do |node_id|
  existing_alias = client_aliases[node_id]
  if existing_alias && existing_alias['client_name'] && !existing_alias['client_name'].empty?
    discovered_clients[node_id]['client_name'] = existing_alias['client_name']
    next
  end

  base_name = discovered_clients[node_id]['base_name']
  candidate = base_name
  suffix = 1

  while used_names.include?(candidate)
    candidate = "#{base_name}-#{suffix}"
    suffix += 1
  end

  client_aliases[node_id] = {
    'client_name' => candidate,
    'base_name' => base_name,
    'assigned_at' => Time.now.utc.iso8601
  }
  discovered_clients[node_id]['client_name'] = candidate
  used_names << candidate
end

current_clients = discovered_clients

assigned_names_log = current_clients.map { |node_id, data| "#{node_id}->#{data['client_name']}" }
Chef::Log.info("Bareos: found #{current_clients.size} client(s): #{assigned_names_log.join(', ')}")

# ── Determine obsolete clients from disk ─────────────────────────────────────
bareos_dir = '/etc/bareos/bareos-dir.d'
client_dir = "#{bareos_dir}/client"
job_dir    = "#{bareos_dir}/job"

existing_client_ids = ::Dir.exist?(client_dir) ?
  ::Dir.glob("#{client_dir}/*.conf").map { |f| ::File.basename(f, '.conf') }.reject { |f| f == 'bareos-fd' } :
  []

active_client_names = current_clients.values.map { |v| v['client_name'] }.uniq
obsolete_ids = existing_client_ids - active_client_names
Chef::Log.info("Bareos: obsolete clients to remove: #{obsolete_ids.join(', ')}") if obsolete_ids.any?

# ── Delete obsolete client + all associated job configs ───────────────────────
obsolete_ids.each do |client_id|
  # client definition
  file "#{client_dir}/#{client_id}.conf" do
    action :delete
    notifies :run, 'execute[bconsole reload]', :delayed
  end

  # backup (daily/weekly/monthly) + restore jobs  (pattern: <role>-<client_id>-<daily|weekly|monthly|restore>.conf)
  escaped_client_id = Regexp.escape(client_id)
  ::Dir.glob("#{job_dir}/*.conf").select { |f| ::File.basename(f).match?(/-#{escaped_client_id}-(daily|weekly|monthly|restore)\.conf$/) }.each do |job_file|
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
    client_name = client_data['client_name']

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

    # Create daily backup job
    template "#{job_dir}/#{role_name}-#{client_name}-daily.conf" do
      source 'backup-job-daily.conf.erb'
      owner  'bareos'
      group  'bareos'
      mode   '0600'
      variables(
        client_name: client_name,
        role_name: role_name
      )
      notifies :run, 'execute[bconsole reload]', :delayed
    end

    # Create weekly backup job
    template "#{job_dir}/#{role_name}-#{client_name}-weekly.conf" do
      source 'backup-job-weekly.conf.erb'
      owner  'bareos'
      group  'bareos'
      mode   '0600'
      variables(
        client_name: client_name,
        role_name: role_name
      )
      notifies :run, 'execute[bconsole reload]', :delayed
    end

    # Create monthly backup job
    template "#{job_dir}/#{role_name}-#{client_name}-monthly.conf" do
      source 'backup-job-monthly.conf.erb'
      owner  'bareos'
      group  'bareos'
      mode   '0600'
      variables(
        client_name: client_name,
        role_name: role_name
      )
      notifies :run, 'execute[bconsole reload]', :delayed
    end

    # Remove legacy single backup job file if it exists.
    file "#{job_dir}/#{role_name}-#{client_name}-backup.conf" do
      action :delete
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

file alias_map_file do
  content lazy { JSON.pretty_generate(client_aliases) + "\n" }
  owner 'root'
  group 'bareos'
  mode '0640'
  action :create
end

# Persist registered clients to node attributes for visibility / auditing
ruby_block 'Save registered clients to node' do
  block do
    node.normal['backup']['registered_clients'] = current_clients
    node.save
  end
  action :run
end

execute 'bconsole reload' do
  command 'echo reload | bconsole'
  action :nothing
end

ruby_block 'Search and register backup clients' do
  block do
    require 'chef/search/query'
    require 'fileutils'
    
    # Try to get server name from file first, then node attributes, then node name
    current_server_name = if ::File.exist?('/etc/bareos/server_name')
                            ::File.read('/etc/bareos/server_name').strip
                          else
                            node['backup']['server_name'] || node['name']
                          end
    Chef::Log.info("Searching for backup clients registered to server: #{current_server_name}")
    
    # Get existing client configuration files from disk
    bareos_dir = "/etc/bareos/bareos-dir.d"
    client_dir = "#{bareos_dir}/client"
    existing_client_ids = []
    
    if Dir.exist?(client_dir)
      existing_client_ids = Dir.glob("#{client_dir}/*.conf").map { |f| File.basename(f, '.conf') }
      # Exclude default bareos-fd.conf from removal consideration
      existing_client_ids.reject! { |f| f == 'bareos-fd' }
      Chef::Log.info("Found #{existing_client_ids.length} existing client configuration(s) on disk: #{existing_client_ids.join(', ')}")
    end
    
    query = Chef::Search::Query.new
    search_query = "backup_client:true AND backup_server_name:#{current_server_name}"
    
    begin
      search_result = query.search(:node, search_query)
      backup_clients = search_result.first || []
      
      Chef::Log.info("Found #{backup_clients.length} backup client(s) in Chef search")
      
      node.normal['backup']['registered_clients'] = {}
      current_client_ids = []
      
      backup_clients.each do |client_node|
        client_id = client_node.name
        client_fqdn = client_node['ipaddress']
        client_password = client_node['backup']['password']
        client_role = client_node['backup']['role'] || 'default'
        
        Chef::Log.info("Registering client: #{client_id} (#{client_fqdn}) with role: #{client_role}")
        
        node.normal['backup']['registered_clients'][client_id] = {
          'ipaddress' => client_fqdn,
          'password' => client_password,
          'role' => client_role
        }
        current_client_ids << client_id
      end
      
      # Identify clients to remove (exist on disk but not in Chef search results)
      clients_to_remove = existing_client_ids - current_client_ids
      
      if clients_to_remove.any?
        Chef::Log.info("Clients to be removed: #{clients_to_remove.join(', ')}")
        
        # Remove all files related to obsolete clients from all subdirectories
        clients_to_remove.each do |client_id|
          files_removed = 0
          
          # Search through all subdirectories in bareos-dir.d
          Dir.glob("#{bareos_dir}/**/*.conf").each do |conf_file|
            filename = File.basename(conf_file)
            
            # Check if filename contains the client_id
            # Matches patterns like: client_id.conf, *-client_id-*.conf, *-client_id.conf
            if filename == "#{client_id}.conf" || filename.include?("-#{client_id}-") || filename.end_with?("-#{client_id}.conf")
              Chef::Log.info("Removing file: #{conf_file}")
              FileUtils.rm_f(conf_file)
              files_removed += 1
            end
          end
          
          Chef::Log.info("Removed #{files_removed} configuration file(s) for client: #{client_id}")
        end
      else
        Chef::Log.info("No obsolete clients to remove")
      end
      
      node.save
      
    rescue => e
      Chef::Log.warn("Failed to search for backup clients: #{e.message}")
      Chef::Log.warn(e.backtrace.join("\n"))
      node.normal['backup']['registered_clients'] = {}
    end
  end
  action :run
  notifies :run, 'execute[bconsole reload]', :delayed
end

backup_clients = node['backup']['registered_clients'] || {}

if backup_clients.nil? || backup_clients.empty?
  Chef::Log.info('==> No backup clients found')
else
  clients = backup_clients
  Chef::Log.info('Deploying clients...')
  clients.each do |client_id, client_data|
    client_fqdn = client_data['ipaddress']
    password = client_data['password']
    role_name = client_data['role']

    template "/etc/bareos/bareos-dir.d/client/#{client_id}.conf" do
      source 'client-fd.conf.erb'
      owner  'bareos'
      group  'bareos'
      mode   '0600'
      sensitive true
      action :create
      variables(
        :client_id =>     "#{client_id}",
        :address =>       "#{client_fqdn}",
        :password =>      "#{password}"
      )
      notifies :run, 'execute[bconsole reload]', :immediately
    end

    template "/etc/bareos/bareos-dir.d/job/#{role_name}-#{client_id}-backup.conf" do
      source 'backup-job.conf.erb'
      owner  'bareos'
      group  'bareos'
      mode   '0600'
      action :create
      variables(
        :client_id =>     "#{client_id}",
        :role_name =>     "#{role_name}"
      )
      notifies :run, 'execute[bconsole reload]', :immediately
    end

    template "/etc/bareos/bareos-dir.d/job/#{role_name}-#{client_id}-restore.conf" do
      source 'restore-job.conf.erb'
      owner  'bareos'
      group  'bareos'
      mode   '0600'
      action :create
      variables(
        :client_id =>     "#{client_id}",
        :role_name =>     "#{role_name}"
      )
      notifies :run, 'execute[bconsole reload]', :immediately
    end
  end
end

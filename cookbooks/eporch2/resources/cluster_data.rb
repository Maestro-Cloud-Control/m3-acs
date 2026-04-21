provides :cluster_data
unified_mode true

property :query, String, required: true, description: 'Chef search query string'
property :chef_role, String, required: true, description: 'Chef role'
property :output_attribute, String, default: 'cluster_data', description: 'Node run_state key to store results'
property :minimum_nodes, Integer, default: 3, description: 'Minimum number of nodes expected in the cluster'
property :wait_for_nodes, [true, false], default: true, description: 'Whether to wait for the expected number of nodes to be found before proceeding'
property :search_timeout, Integer, default: 300, description: 'Maximum time in seconds to wait for the expected number of nodes to be found'
property :update_hosts, [true, false], default: false, description: 'Whether to update /etc/hosts with cluster nodes'

action :wait do
  ruby_block "Wait for nodes: #{new_resource.query}" do
    block do
      require 'chef/search/query'
      
      query = Chef::Search::Query.new
      max_iterations = 30
      iteration_timeout = 10
      iteration = 0
      nodes_found = false
      
      Chef::Log.info("Waiting for minimum #{new_resource.minimum_nodes} nodes matching query: #{new_resource.query}")
      
      until nodes_found || iteration >= max_iterations
        iteration += 1
        search_result = query.search(:node, new_resource.query)
        found_count = search_result.first.size
        
        Chef::Log.info("Iteration #{iteration}/#{max_iterations}: Found #{found_count}/#{new_resource.minimum_nodes} nodes")
        
        if found_count >= new_resource.minimum_nodes
          nodes_found = true
          Chef::Log.info("Successfully found minimum #{new_resource.minimum_nodes} nodes")
        else
          Chef::Log.warn("Expected at least #{new_resource.minimum_nodes} nodes, but found only #{found_count}. Waiting #{iteration_timeout} seconds...")
          sleep iteration_timeout unless iteration >= max_iterations
        end
      end
      
      unless nodes_found
        Chef::Log.error("Timeout: Could not find minimum #{new_resource.minimum_nodes} nodes after #{max_iterations} iterations")
        raise "Timeout waiting for minimum nodes in cluster"
      end
    end
  end
end

action :update do
  ruby_block "search nodes: #{new_resource.query}" do
    block do
      require 'chef/search/query'
      
      Chef::Log.debug("Searching for cluster nodes: #{new_resource.query}")
      
      query = Chef::Search::Query.new
      search_result = query.search(:node, new_resource.query)
      
      Chef::Log.debug("Search returned #{search_result.first.size} nodes")
      
      nodes_map = []
      
      search_result.first.each_with_index do |n, idx|
        begin
          # Safely access metadata with fallbacks
          metadata = n['metadata']&.dig(new_resource.chef_role) || {}
          hostname = metadata['hostname'] || n['hostname'] || n['name']
          domain = metadata['domain'] || n['domain'] || ''
          role = metadata['role'] || new_resource.chef_role
          node_id = metadata['node_id'] || ''
          
          Chef::Log.debug("Node #{idx + 1}: hostname=#{hostname}, domain=#{domain}, ip=#{n['ipaddress']}, node_id=#{n['node_id']}")
          
          node_info = {
            'hostname'  => hostname,
            'domain'    => domain,
            'fqdn'      => domain.empty? ? hostname : "#{hostname}.#{domain}",
            'role'      => role,
            'node_id'   => node_id,
            'ipaddress' => n['ipaddress']
          }
          nodes_map << node_info
        rescue => e
          Chef::Log.error("Error processing node #{n['name']}: #{e.message}")
          Chef::Log.debug("Node metadata: #{n['metadata'].inspect}")
        end
      end
      
      # Store in node.run_state for access within the same chef run
      node.run_state[new_resource.output_attribute] = nodes_map.sort_by { |n| n['hostname'] }
      
      Chef::Log.info("Stored #{nodes_map.length} nodes in node.run_state['#{new_resource.output_attribute}']")
      
      # Update /etc/hosts if requested
      if new_resource.update_hosts
        hosts_file = '/etc/hosts'
        marker_begin = "# BEGIN #{new_resource.output_attribute.upcase}"
        marker_end = "# END #{new_resource.output_attribute.upcase}"
        
        # Read current hosts file
        hosts_content = ::File.read(hosts_file)
        
        # Remove old marked section if it exists
        hosts_content.gsub!(/#{Regexp.escape(marker_begin)}.*?#{Regexp.escape(marker_end)}\n?/m, '')
        
        # Build new cluster entries
        cluster_entries = [marker_begin]
        nodes_map.each do |n|
          cluster_entries << "#{n['ipaddress']}\t#{n['fqdn']}\t#{n['hostname']}"
        end
        cluster_entries << marker_end
        
        # Append new cluster entries
        hosts_content = hosts_content.rstrip + "\n" + cluster_entries.join("\n") + "\n"
        
        # Write back to file
        ::File.write(hosts_file, hosts_content)
        
        Chef::Log.info("Updated /etc/hosts with #{nodes_map.length} cluster node entries")
      end
    end
  end
end
# PostgreSQL Cluster Helper Methods
# This module provides standardized methods for node discovery and DNS/IP collection

module PostgreSQLClusterHelpers
  # Wait for all 3 cluster nodes (1 master + 2 replicas) and collect their information
  # Returns a hash with DNS names and IP addresses for all nodes
  def wait_for_cluster_nodes(unique_id, domain)
    require 'chef/search/query'
    
    cluster_info = {
      'master_dns' => nil,
      'replica1_dns' => nil, 
      'replica2_dns' => nil,
      'master_ip' => nil,
      'replica1_ip' => nil,
      'replica2_ip' => nil,
      'nodes_ready' => false
    }
    
    tries = 0
    until cluster_info['nodes_ready'] || tries >= 60  # Wait up to 10 minutes
      Chef::Log.info("Waiting for all 3 PostgreSQL cluster nodes to be ready... (attempt #{tries + 1}/60)")
      
      # Search for all nodes in this cluster
      search_results = search(:node, "roles:postgresql_cluster AND metadata_postgresql_cluster_unique_id:#{unique_id}")
      
      if search_results.size >= 3
        Chef::Log.info("Found #{search_results.size} PostgreSQL cluster nodes")
        
        # Organize nodes by their IDs
        nodes_by_id = {}
        search_results.each do |cluster_node|
          node_id = cluster_node['metadata']['postgresql_cluster']['node_id']
          nodes_by_id[node_id] = cluster_node
        end
        
        # Check if we have all required nodes (1, 2, 3)
        if nodes_by_id.key?('1') && nodes_by_id.key?('2') && nodes_by_id.key?('3')
          # Collect DNS names
          cluster_info['master_dns'] = "postgresql1.#{domain}"
          cluster_info['replica1_dns'] = "postgresql2.#{domain}"
          cluster_info['replica2_dns'] = "postgresql3.#{domain}"
          
          # Collect IP addresses
          cluster_info['master_ip'] = nodes_by_id['1']['ipaddress']
          cluster_info['replica1_ip'] = nodes_by_id['2']['ipaddress'] 
          cluster_info['replica2_ip'] = nodes_by_id['3']['ipaddress']
          
          cluster_info['nodes_ready'] = true
          
          Chef::Log.info("All 3 PostgreSQL cluster nodes are ready:")
          Chef::Log.info("  Master (node1): #{cluster_info['master_dns']} -> #{cluster_info['master_ip']}")
          Chef::Log.info("  Replica1 (node2): #{cluster_info['replica1_dns']} -> #{cluster_info['replica1_ip']}")
          Chef::Log.info("  Replica2 (node3): #{cluster_info['replica2_dns']} -> #{cluster_info['replica2_ip']}")
          
          break
        else
          missing_nodes = ['1', '2', '3'] - nodes_by_id.keys
          Chef::Log.info("Missing PostgreSQL cluster nodes: #{missing_nodes.join(', ')}")
        end
      else
        Chef::Log.info("Only #{search_results.size}/3 PostgreSQL cluster nodes found")
      end
      
      sleep 10
      tries += 1
    end
    
    unless cluster_info['nodes_ready']
      raise "Timeout waiting for all 3 PostgreSQL cluster nodes to be ready after #{tries} attempts"
    end
    
    cluster_info
  end
  
  # Build /etc/hosts entries for all cluster nodes
  def build_hosts_entries(cluster_info)
    entries = []
    entries << "#{cluster_info['master_ip']} #{cluster_info['master_dns']}"
    entries << "#{cluster_info['replica1_ip']} #{cluster_info['replica1_dns']}"
    entries << "#{cluster_info['replica2_ip']} #{cluster_info['replica2_dns']}"
    entries.join("\n")
  end
  
  # Store cluster information in node attributes for easy access
  def store_cluster_info(cluster_info)
    node.normal['postgresql_cluster'] ||= {}
    node.normal['postgresql_cluster']['master_dns'] = cluster_info['master_dns']
    node.normal['postgresql_cluster']['replica1_dns'] = cluster_info['replica1_dns']
    node.normal['postgresql_cluster']['replica2_dns'] = cluster_info['replica2_dns']
    node.normal['postgresql_cluster']['master_ip'] = cluster_info['master_ip']
    node.normal['postgresql_cluster']['replica1_ip'] = cluster_info['replica1_ip']
    node.normal['postgresql_cluster']['replica2_ip'] = cluster_info['replica2_ip']
    
    # Also store in nodes_dns format for backward compatibility
    node.normal['nodes_dns'] ||= {}
    node.normal['nodes_dns']['1'] = cluster_info['master_dns']
    node.normal['nodes_dns']['2'] = cluster_info['replica1_dns'] 
    node.normal['nodes_dns']['3'] = cluster_info['replica2_dns']
  end
end

# Make helper methods available to Chef recipes
Chef::Recipe.include PostgreSQLClusterHelpers
Chef::Resource.include PostgreSQLClusterHelpers

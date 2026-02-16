# PostgreSQL Patroni Cluster Helper Methods
# This module provides standardized methods for node discovery and certificate distribution

module PostgreSQLPatroniClusterHelpers
  # Wait for all cluster nodes and collect their information
  # Returns a hash with node information for all nodes in the cluster
  def wait_for_patroni_cluster_nodes(unique_id, domain)
    require 'chef/search/query'
    
    cluster_info = {
      'etcd_nodes' => [],
      'haproxy_nodes' => [],
      'psql_nodes' => [],
      'all_nodes' => [],
      'nodes_ready' => false
    }
    
    tries = 0
    until cluster_info['nodes_ready'] || tries >= 60  # Wait up to 10 minutes
      Chef::Log.info("Waiting for all PostgreSQL Patroni cluster nodes to be ready... (attempt #{tries + 1}/60)")
      
      # Search for all nodes in this cluster
      search_results = search(:node, "metadata_postgresql_patroni_cluster_ha_unique_id:#{unique_id}")
      
      if search_results.size >= 8  # 3 psql + 3 etcd + 2 haproxy
        Chef::Log.info("Found #{search_results.size} PostgreSQL Patroni cluster nodes")
        
        psql_count = 0
        etcd_count = 0
        haproxy_count = 0
        
        search_results.each do |cluster_node|
          node_id = cluster_node['metadata']['postgresql_patroni_cluster_ha']['node_id']
          
          # Format DNS name based on node type
          dns_name = case node_id
                     when /^psql(\d+)$/
                       "psql#{$1}.#{domain}"
                     when /^etcd(\d+)$/
                       "etcd#{$1}.#{domain}"
                     when /^haproxy(\d+)$/
                       "postgresql#{$1}.#{domain}"
                     else
                       "#{node_id}.#{domain}"
                     end
          
          node_info = {
            'node_id' => node_id,
            'fqdn' => cluster_node['fqdn'],
            'ipaddress' => cluster_node['ipaddress'],
            'dns_name' => dns_name
          }
          
          case node_id
          when /^psql\d+$/
            cluster_info['psql_nodes'] << node_info
            psql_count += 1
          when /^etcd\d+$/
            cluster_info['etcd_nodes'] << node_info
            etcd_count += 1
          when /^haproxy\d+$/
            cluster_info['haproxy_nodes'] << node_info
            haproxy_count += 1
          end
          
          cluster_info['all_nodes'] << node_info
        end
        
        # Check if we have all required nodes (3 psql + 3 etcd + 2 haproxy)
        if psql_count >= 3 && etcd_count >= 3 && haproxy_count >= 2
          cluster_info['nodes_ready'] = true
          
          Chef::Log.info("All PostgreSQL Patroni cluster nodes are ready:")
          cluster_info['etcd_nodes'].each do |node|
            Chef::Log.info("  #{node['node_id']}: #{node['dns_name']} -> #{node['ipaddress']}")
          end
          cluster_info['psql_nodes'].each do |node|
            Chef::Log.info("  #{node['node_id']}: #{node['dns_name']} -> #{node['ipaddress']}")
          end
          cluster_info['haproxy_nodes'].each do |node|
            Chef::Log.info("  #{node['node_id']}: #{node['dns_name']} -> #{node['ipaddress']}")
          end
          
          break
        else
          Chef::Log.info("Not all nodes ready: psql=#{psql_count}/3, etcd=#{etcd_count}/3, haproxy=#{haproxy_count}/2")
        end
      else
        Chef::Log.info("Only #{search_results.size}/8 PostgreSQL Patroni cluster nodes found")
      end
      
      sleep 10
      tries += 1
    end
    
    unless cluster_info['nodes_ready']
      raise "Timeout waiting for all PostgreSQL Patroni cluster nodes to be ready after #{tries} attempts"
    end
    
    cluster_info
  end
  
  # Build /etc/hosts entries for all cluster nodes
  def build_patroni_hosts_entries(cluster_info)
    entries = []
    cluster_info['all_nodes'].each do |node|
      entries << "#{node['ipaddress']} #{node['dns_name']}"
    end
    entries.join("\n")
  end
  
  # Store cluster information in node attributes for easy access
  def store_patroni_cluster_info(cluster_info)
    node.normal['postgresql_patroni_cluster_ha'] ||= {}
    node.normal['postgresql_patroni_cluster_ha']['cluster_info'] = cluster_info
    
    # Store etcd nodes
    cluster_info['etcd_nodes'].each_with_index do |etcd_node, index|
      node.normal['postgresql_patroni_cluster_ha']["etcd#{index + 1}_ip"] = etcd_node['ipaddress']
      node.normal['postgresql_patroni_cluster_ha']["etcd#{index + 1}_dns"] = etcd_node['dns_name']
    end
    
    # Store haproxy nodes
    cluster_info['haproxy_nodes'].each_with_index do |haproxy_node, index|
      node.normal['postgresql_patroni_cluster_ha']["haproxy#{index + 1}_ip"] = haproxy_node['ipaddress']
      node.normal['postgresql_patroni_cluster_ha']["haproxy#{index + 1}_dns"] = haproxy_node['dns_name']
    end
    
    # Store psql nodes
    cluster_info['psql_nodes'].each_with_index do |psql_node, index|
      node.normal['postgresql_patroni_cluster_ha']["psql#{index + 1}_ip"] = psql_node['ipaddress']
      node.normal['postgresql_patroni_cluster_ha']["psql#{index + 1}_dns"] = psql_node['dns_name']
    end
  end
end

# Make helper methods available to Chef recipes
Chef::Recipe.include PostgreSQLPatroniClusterHelpers
Chef::Resource.include PostgreSQLPatroniClusterHelpers

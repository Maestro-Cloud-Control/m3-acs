# MongoDB Cluster Helper Methods
# This module provides standardized methods for node discovery and DNS/IP collection

module MongoDBClusterHelpers
  # Wait for all 3 cluster nodes (1 master + 2 replicas) and collect their information
  # Returns a hash with DNS names and IP addresses for all nodes
  def wait_for_cluster_nodes(unique_id, domain, expected_nodes)
    require 'chef/search/query'

    tries = 0
    cluster_nodes = {}

    until cluster_nodes.size >= expected_nodes || tries >= 60
      Chef::Log.info("Waiting for #{expected_nodes} MongoDB nodes (attempt #{tries + 1}/60)")

      results = search(:node, "roles:mongodb_cluster AND metadata_mongodb_cluster_unique_id:#{unique_id}")

      results.each do |n|
        node_id = n['metadata']['mongodb_cluster']['node_id']
        hostname = n['metadata']['mongodb_cluster']['hostname']
        cluster_nodes[node_id] ||= {
          'dns' => "#{hostname}.#{domain}",
          'ip'  => n['ipaddress']
        }
        Chef::Log.info(cluster_nodes[node_id])
      end
      
      Chef::Log.info("Found #{cluster_nodes.size}/#{expected_nodes} MongoDB nodes")

      sleep 10
      tries += 1
    end

    raise "Timeout waiting for MongoDB nodes" if cluster_nodes.size < expected_nodes
    
    
    ordered = cluster_nodes.sort_by { |id, _| id.to_i }.to_h
    port = node['metadata']['mongodb_cluster']['port']
    hosts = ordered.values.map { |n| "#{n['dns']}:#{port}" }.join(',')

    mongo_uri = "mongodb://#{hosts}/?replicaSet=#{node['mongodb']['replset']}"

    {
      'nodes' => ordered,
      'hosts' => hosts,
      'mongo_uri' => mongo_uri,
      'ready' => true
    }
  end

  # Build /etc/hosts entries for all cluster nodes
  def build_hosts_entries(cluster_info)
    cluster_info['nodes']
      .map { |_, v| "#{v['ip']} #{v['dns']}" }
      .join("\n")
  end

  # Store cluster information in node attributes for easy access
  def store_cluster_info(cluster_info)
    node.normal['mongodb_cluster'] ||= {}
    node.normal['mongodb_cluster']['nodes'] = cluster_info['nodes']
    node.normal['mongodb_cluster']['mongo_uri'] = cluster_info['mongo_uri']
    node.normal['mongodb_cluster']['hosts'] = cluster_info['hosts']

    # legacy compatibility
    node.normal['nodes_dns'] ||= {}
    cluster_info['nodes'].each do |node_id, data|
      node.normal['nodes_dns'][node_id] = data['dns']
    end
  end
  
  def all_mongo_nodes_ready(expected_nodes)
    nodes = search(
      :node,
      'roles:mongodb_cluster AND shared_mongod_ready:true'
    )
    Chef::Log.info("Mongo ready nodes: #{nodes.count}")
    nodes.count >= expected_nodes
  end
end

# Make helper methods available to Chef recipes
Chef::Recipe.include MongoDBClusterHelpers
Chef::Resource.include MongoDBClusterHelpers

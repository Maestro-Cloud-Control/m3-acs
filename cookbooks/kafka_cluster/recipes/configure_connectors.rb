#
# Cookbook:: kafka_cluster
# Recipe:: configure_connectors
#
# Copyright:: 2024, The Authors, All Rights Reserved.
#
# Configures Kafka Connect connectors

uid = node['metadata']['kafka_node']['unique_id']
node_id = node['metadata']['kafka_node']['node_id']
domain = node['metadata']['kafka_node']['domain']

# Only deploy connectors from node 1 to avoid conflicts
if node_id == '1'

  # Wait for Kafka Connect to be ready before deploying connectors
  ruby_block 'Wait for Kafka Connect to be ready' do
    block do
      connect_ready = false
      retries = 0
      max_retries = 30
      
      until connect_ready || retries >= max_retries
        begin
          protocols = ['https', 'http']
          
          protocols.each do |protocol|
            if protocol == 'https'
              cmd = "curl -s -o /dev/null -w '%{http_code}' " \
                    "--cert #{node['kafka']['dir']}/ssl/kafka.fullchain.crt " \
                    "--key #{node['kafka']['dir']}/ssl/kafka.key " \
                    "--cacert #{node['kafka']['dir']}/ssl/kafka-ca.crt " \
                    "--connect-timeout 5 " \
                    "#{protocol}://kafka#{node_id}.#{domain}:8083/"
            else
              cmd = "curl -s -o /dev/null -w '%{http_code}' " \
                    "--connect-timeout 5 " \
                    "#{protocol}://kafka#{node_id}.#{domain}:8083/"
            end
            
            result = `#{cmd}`.strip
            
            if result == '200'
              Chef::Log.info("Kafka Connect is ready on kafka#{node_id}.#{domain}:8083 (#{protocol.upcase})")
              node.run_state['connect_protocol'] = protocol
              node.run_state['connect_host'] = "kafka#{node_id}.#{domain}"
              connect_ready = true
              break
            end
          end
          
          if !connect_ready
            Chef::Log.info("Waiting for Kafka Connect to be ready... (#{retries}/#{max_retries})")
            sleep 10
            retries += 1
          end
        rescue => e
          Chef::Log.info("Waiting for Kafka Connect to be ready... (#{retries}/#{max_retries}) - #{e.message}")
          sleep 10
          retries += 1
        end
      end
      
      if !connect_ready
        raise "Kafka Connect failed to start after #{max_retries} retries"
      end
    end
  end

  # Ensure connectors config directory exists
  directory "#{node['kafka']['dir']}/config/connect/connectors" do
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0755'
    recursive true
    action :create
  end

  # Create audit-events topic before deploying connector
  ruby_block 'Create audit-events topic' do
    block do
      protocol = node.run_state['connect_protocol'] || 'http'
      host = "kafka#{node_id}.#{domain}"
      
      # For topic creation, try SSL first, then fallback to plaintext if SSL fails
      topic_created = false
      
      # Check if topic already exists using plaintext first (more reliable)
      list_topics_cmd = "#{node['kafka']['dir']}/bin/kafka-topics.sh " \
                        "--bootstrap-server #{host}:9092 " \
                        "--command-config #{node['kafka']['dir']}/ssl/client.properties " \
                        "--list"
      begin
        existing_topics = `#{list_topics_cmd}`.strip
        
        if existing_topics.include?('audit-events')
          Chef::Log.info("Topic 'audit-events' already exists")
          topic_created = true
        else
          Chef::Log.info("Creating topic 'audit-events' with 15 partitions and replication factor 1")
          
          # Try creating topic with plaintext connection (more reliable for admin operations)
          create_topic_cmd = "#{node['kafka']['dir']}/bin/kafka-topics.sh " \
                             "--bootstrap-server #{host}:9092 " \
                             "--command-config #{node['kafka']['dir']}/ssl/client.properties " \
                             "--create " \
                             "--topic audit-events " \
                             "--partitions 15 " \
                             "--replication-factor 1"
          
          create_result = `#{create_topic_cmd}`
          
          if $?.exitstatus == 0
            Chef::Log.info("Topic 'audit-events' created successfully")
            topic_created = true
          else
            Chef::Log.error("Failed to create topic 'audit-events': #{create_result}")
          end
        end
      rescue => e
        Chef::Log.error("Error during topic creation: #{e.message}")
      end
      
      unless topic_created
        raise "Failed to create audit-events topic"
      end
    end
  end

  # Debug: Check current connectors before deployment
  ruby_block 'Debug: List existing connectors' do
    block do
      protocol = node.run_state['connect_protocol'] || 'http'
      host = "kafka#{node_id}.#{domain}"
      
      if protocol == 'https'
        list_cmd = "curl -s " \
                   "--cert #{node['kafka']['dir']}/ssl/kafka.fullchain.crt " \
                   "--key #{node['kafka']['dir']}/ssl/kafka.key " \
                   "--cacert #{node['kafka']['dir']}/ssl/kafka-ca.crt " \
                   "#{protocol}://#{host}:8083/connectors"
      else
        list_cmd = "curl -s #{protocol}://#{host}:8083/connectors"
      end
      
      connectors_response = `#{list_cmd}`
      Chef::Log.info("DEBUG: Current connectors: #{connectors_response}")
      
      # Check specific connector status
      if protocol == 'https'
        status_cmd = "curl -s " \
                     "--cert #{node['kafka']['dir']}/ssl/kafka.fullchain.crt " \
                     "--key #{node['kafka']['dir']}/ssl/kafka.key " \
                     "--cacert #{node['kafka']['dir']}/ssl/kafka-ca.crt " \
                     "-w 'HTTP_STATUS:%{http_code}' " \
                     "#{protocol}://#{host}:8083/connectors/audit-jdbc-sink"
      else
        status_cmd = "curl -s " \
                     "-w 'HTTP_STATUS:%{http_code}' " \
                     "#{protocol}://#{host}:8083/connectors/audit-jdbc-sink"
      end
      
      status_response = `#{status_cmd}`
      if status_response.include?('HTTP_STATUS:200')
        Chef::Log.info("DEBUG: Connector 'audit-jdbc-sink' EXISTS")
      elsif status_response.include?('HTTP_STATUS:404')
        Chef::Log.info("DEBUG: Connector 'audit-jdbc-sink' does NOT exist")
      else
        Chef::Log.info("DEBUG: Connector status check response: #{status_response}")
      end
    end
  end

  # Create JDBC Sink Connector configuration file
  template "#{node['kafka']['dir']}/config/connect/connectors/audit-jdbc-sink-connector.json" do
    source 'audit-jdbc-sink-connector.json.erb'
    owner node['kafka']['user']
    group node['kafka']['group']
    mode '0644'
    variables(
      connector_name: 'audit-jdbc-sink',
      connector_class: 'io.confluent.connect.jdbc.JdbcSinkConnector',
      tasks_max: 1,
      topics: 'audit-events',
      connection_url: "jdbc:#{node['metadata']['kafka_node']['connector_db_url']}/audit?ApplicationName=kafka-connect",
      connection_user: node['metadata']['kafka_node']['connector_db_username'],
      connection_password: node['metadata']['kafka_node']['connector_db_password'],
      table_name_format: 'audit_event',
      auto_evolve: 'true',
      schema_registry_url: node['metadata']['kafka_node']['schema_registry_url'],
      timestamp_field: 'timestamp'
    )
    notifies :restart, 'systemd_unit[kafka-connect.service]', :delayed
  end

  # Deploy the JDBC Sink Connector using detected protocol
  ruby_block 'Deploy JDBC Sink Connector' do
    block do
      protocol = node.run_state['connect_protocol'] || 'http'
      host = "kafka#{node_id}.#{domain}"
      
      # Check if JDBC connector is available
      if protocol == 'https'
        plugins_cmd = "curl -s " \
                      "--cert #{node['kafka']['dir']}/ssl/kafka.fullchain.crt " \
                      "--key #{node['kafka']['dir']}/ssl/kafka.key " \
                      "--cacert #{node['kafka']['dir']}/ssl/kafka-ca.crt " \
                      "#{protocol}://#{host}:8083/connector-plugins"
      else
        plugins_cmd = "curl -s #{protocol}://#{host}:8083/connector-plugins"
      end
      
      plugins_response = `#{plugins_cmd}`
      
      if plugins_response.include?('JdbcSinkConnector')
        Chef::Log.info("JDBC Sink Connector is available, proceeding with deployment")
        
        # Deploy the connector
        if protocol == 'https'
          deploy_cmd = "curl -X POST " \
                       "--cert #{node['kafka']['dir']}/ssl/kafka.fullchain.crt " \
                       "--key #{node['kafka']['dir']}/ssl/kafka.key " \
                       "--cacert #{node['kafka']['dir']}/ssl/kafka-ca.crt " \
                       "-H 'Content-Type: application/json' " \
                       "-H 'Accept: application/json' " \
                       "-w 'HTTP_STATUS:%{http_code}\\nHTTP_RESPONSE:\\n' " \
                       "-d @#{node['kafka']['dir']}/config/connect/connectors/audit-jdbc-sink-connector.json " \
                       "#{protocol}://#{host}:8083/connectors"
        else
          deploy_cmd = "curl -X POST " \
                       "-H 'Content-Type: application/json' " \
                       "-H 'Accept: application/json' " \
                       "-w 'HTTP_STATUS:%{http_code}\\nHTTP_RESPONSE:\\n' " \
                       "-d @#{node['kafka']['dir']}/config/connect/connectors/audit-jdbc-sink-connector.json " \
                       "#{protocol}://#{host}:8083/connectors"
        end
        
        deploy_response = `#{deploy_cmd}`
        
        # Parse the response to extract status code
        if deploy_response =~ /HTTP_STATUS:(\d+)/
          status_code = $1
          
          case status_code
          when '201', '200'
            Chef::Log.info("JDBC Sink Connector deployed successfully!")
          when '409'
            Chef::Log.info("JDBC Sink Connector already exists")
          when '400'
            Chef::Log.error("Bad request - check connector configuration")
          when '404'
            Chef::Log.error("Not found - check URL or connector plugin availability")
          when '500'
            Chef::Log.error("Internal server error")
          else
            Chef::Log.error("Failed to deploy connector. Status: #{status_code}")
          end
        else
          Chef::Log.error("Could not parse deployment response")
        end
      else
        Chef::Log.error("JDBC Sink Connector is not available")
      end
    end
    only_if { ::File.exist?("#{node['kafka']['dir']}/config/connect/connectors/audit-jdbc-sink-connector.json") }
    not_if {
      # Check if connector already exists
      protocol = node.run_state['connect_protocol'] || 'http'
      host = "kafka#{node_id}.#{domain}"
      
      if protocol == 'https'
        cmd = "curl -s " \
              "--cert #{node['kafka']['dir']}/ssl/kafka.fullchain.crt " \
              "--key #{node['kafka']['dir']}/ssl/kafka.key " \
              "--cacert #{node['kafka']['dir']}/ssl/kafka-ca.crt " \
              "-o /dev/null -w '%{http_code}' " \
              "#{protocol}://#{host}:8083/connectors/audit-jdbc-sink"
      else
        cmd = "curl -s " \
              "-o /dev/null -w '%{http_code}' " \
              "#{protocol}://#{host}:8083/connectors/audit-jdbc-sink"
      end
      
      result = `#{cmd}`.strip
      if result == '200'
        Chef::Log.info("Connector audit-jdbc-sink already exists")
        true
      else
        Chef::Log.info("Connector audit-jdbc-sink does not exist, will create it")
        false
      end
    }
    sensitive true
  end

  # Keep connector configuration for reference and troubleshooting
  log "JDBC Sink Connector configuration saved to #{node['kafka']['dir']}/config/connect/connectors/audit-jdbc-sink-connector.json"

  # Check connector status
  ruby_block 'Check connector status' do
    block do
      begin
        protocol = node.run_state['connect_protocol'] || 'https'
        host = "kafka#{node_id}.#{domain}"
        
        if protocol == 'https'
          cmd = "curl -s " \
                "--cert #{node['kafka']['dir']}/ssl/kafka.fullchain.crt " \
                "--key #{node['kafka']['dir']}/ssl/kafka.key " \
                "--cacert #{node['kafka']['dir']}/ssl/kafka-ca.crt " \
                "#{protocol}://#{host}:8083/connectors/audit-jdbc-sink/status"
        else
          cmd = "curl -s " \
                "#{protocol}://#{host}:8083/connectors/audit-jdbc-sink/status"
        end
        
        response = `#{cmd}`
        
        if $?.exitstatus == 0 && !response.empty?
          require 'json'
          status = JSON.parse(response)
          
          if status && status['connector']
            connector_state = status['connector']['state']
            Chef::Log.info("JDBC Sink Connector status: #{connector_state}")
            
            if status['tasks'] && !status['tasks'].empty?
              running_tasks = status['tasks'].count { |task| task['state'] == 'RUNNING' }
              total_tasks = status['tasks'].size
              Chef::Log.info("Tasks: #{running_tasks}/#{total_tasks} running")
            end
          end
        end
      rescue => e
        Chef::Log.debug("Could not check connector status: #{e.message}")
      end
    end
    sensitive true
  end

  # Helper: Manual connector removal (only runs if force_remove_connector attribute is set)
  ruby_block 'Remove JDBC Sink Connector' do
    block do
      protocol = node.run_state['connect_protocol'] || 'https'
      host = "kafka#{node_id}.#{domain}"
      
      if protocol == 'https'
        delete_cmd = "curl -X DELETE " \
                     "--cert #{node['kafka']['dir']}/ssl/kafka.fullchain.crt " \
                     "--key #{node['kafka']['dir']}/ssl/kafka.key " \
                     "--cacert #{node['kafka']['dir']}/ssl/kafka-ca.crt " \
                     "-w 'HTTP_STATUS:%{http_code}\\nHTTP_RESPONSE:\\n' " \
                     "#{protocol}://#{host}:8083/connectors/audit-jdbc-sink"
      else
        delete_cmd = "curl -X DELETE " \
                     "-w 'HTTP_STATUS:%{http_code}\\nHTTP_RESPONSE:\\n' " \
                     "#{protocol}://#{host}:8083/connectors/audit-jdbc-sink"
      end
      
      delete_response = `#{delete_cmd}`
      Chef::Log.info("Connector removal response: #{delete_response}")
      
      if delete_response =~ /HTTP_STATUS:(\d+)/
        status_code = $1
        case status_code
        when '204'
          Chef::Log.info("Connector removed successfully")
        when '404'
          Chef::Log.info("Connector does not exist")
        else
          Chef::Log.error("Failed to remove connector. Status: #{status_code}")
        end
      end
    end
    only_if { node['kafka']['connect']['force_remove_connector'] == true }
    sensitive true
  end

  log "Kafka Connect connectors configured successfully from node #{node_id}"

else
  log "Skipping connector configuration on node #{node_id} - only deploying from node 1"
end

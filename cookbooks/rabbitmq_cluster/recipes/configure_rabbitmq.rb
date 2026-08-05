require 'base64'

node_id = node['metadata']['rabbitmq_cluster']['node_id']
unique_id = node['metadata']['rabbitmq_cluster']['unique_id']
hostname = node['metadata']['rabbitmq_cluster']['hostname']
domain = node['metadata']['rabbitmq_cluster']['domain']
webui_domain = node['metadata']['rabbitmq_cluster']['webui_domain']
configure_ssl = node['metadata']['rabbitmq_cluster']['configure_ssl'] == 'true'
use_pki_cert = node['metadata']['rabbitmq_cluster']['use_pki_cert'] == 'true'
vault_service_name = node['metadata']['rabbitmq_cluster']['vault_service_name']
admin_user_name = node['metadata']['rabbitmq_cluster']['admin_name']
admin_user_password = node['metadata']['rabbitmq_cluster']['admin_password']
port = node['metadata']['rabbitmq_cluster']['configure_ssl'] == 'true' ? 5671 : 5672

if node.dig('metadata', 'rabbitmq_cluster', 'webui_domain').to_s.empty?
  node.override['metadata']['rabbitmq_cluster']['webui_domain'] = node['metadata']['rabbitmq_cluster']['domain']
end

if configure_ssl
  if use_pki_cert
    # Use Vault PKI for certificates
    ruby_block 'Retrieve Vault PKI credentials' do
      block do
        extend Eporch2::Helpers
        vault_details = find_vault_pki_service(vault_service_name)
        node.run_state['vault_pki_token'] = vault_details[:token]
        node.run_state['vault_pki_url'] = vault_details[:url]
        Chef::Log.info("Using Vault PKI server at #{vault_details[:url]}")
      end
      action :run
    end

    # Retrieve PostgreSQL mTLS certificate from Vault PKI
    vault_certificates "RabbitMQ Server Certificate Request" do
      certificate_type 'mtls'
      fqdn "#{hostname}.#{domain}"
      alt_names ["#{hostname}.#{domain}", "#{hostname.gsub(/\d+$/, '')}.#{domain}"]
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      output_dir node['rabbitmq_cluster']['certs_dir']
      cert_filename 'server.crt'
      key_filename 'server.key'
      ca_filename 'ca.crt'
      owner node['rabbitmq_cluster']['user']
      group node['rabbitmq_cluster']['group']
      mode '0600'
      action :create
    end

    vault_certificates "#{hostname}.#{webui_domain}" do
      certificate_type 'external'
      pki_server_uri lazy { node.run_state['vault_pki_url'] }
      access_token lazy { node.run_state['vault_pki_token'] }
      kv_secret_path "*.#{webui_domain}"
      output_dir "#{node['rabbitmq_cluster']['certs_dir']}/http/"
      cert_filename 'server.crt'
      key_filename 'server.key'
      ca_filename 'ca.crt'
      owner node['rabbitmq_cluster']['user']
      group node['rabbitmq_cluster']['group']
      mode '0644'
      action :create
    end
  else
    # Use ssl_certs resource for self-signed certificates
    ssl_certs 'ca_bundle' do
      ca_name 'RabbitMQ Cluster Root CA'
      output_dir node['rabbitmq_cluster']['certs_dir']
      cluster true
      ca_node_id "1"
      node_id node_id
      unique_id unique_id
      role_name 'rabbitmq_cluster'
      key_size 4096
      validity_days 3650
      organization 'RabbitMQ Cluster'
      ca_cert_filename 'ca.crt'
      ca_key_filename 'ca.key'
      owner node['rabbitmq_cluster']['user']
      group node['rabbitmq_cluster']['group']
      action :create_ca
    end

    # Generate PostgreSQL server certificate with SANs
    ssl_certs 'rabbitmq_server_cert' do
      output_dir node['rabbitmq_cluster']['certs_dir']
      ca_node_id "1"
      common_name "#{hostname}.#{domain}"
      san_dns lazy { ["#{hostname}.#{domain}"] }
      san_ip []
      cert_name 'server'
      cert_validity_days 3650
      owner node['rabbitmq_cluster']['user']
      group node['rabbitmq_cluster']['group']
      action :generate_cert
    end

    # Generate PostgreSQL server certificate with SANs
    ssl_certs 'rabbitmq_http_server_cert' do
      output_dir "#{node['vault_cluster']['certs_dir']}/http/"
      ca_node_id "1"
      common_name "#{hostname}.#{webui_domain}"
      san_dns lazy { ["#{hostname}.#{webui_domain}"] }
      san_ip []
      cert_name 'server'
      cert_validity_days 3650
      owner node['rabbitmq_cluster']['user']
      group node['rabbitmq_cluster']['group']
      action :generate_cert
    end
  end
end

execute 'Setup management plugin' do
  command 'rabbitmq-plugins enable rabbitmq_management'
  not_if { File.exist?("#{node['rabbitmq_cluster']['config_dir']}/rabbitmq.conf") }
end

service 'rabbitmq-server' do
  action :stop
  not_if { File.exist?("#{node['rabbitmq_cluster']['config_dir']}/rabbitmq.conf") }
end

file node['rabbitmq_cluster']['cookie_path'] do
  content Base64.strict_encode64(unique_id)
  owner node['rabbitmq_cluster']['user']
  group node['rabbitmq_cluster']['group']
  mode '0400'
  action :create
end

file "/root/.erlang.cookie" do
  content Base64.strict_encode64(unique_id)
  owner node['rabbitmq_cluster']['user']
  group node['rabbitmq_cluster']['group']
  mode '0400'
  action :create
end

template "#{node['rabbitmq_cluster']['config_dir']}/rabbitmq.conf" do
  source 'rabbitmq.conf.erb'
  owner node['rabbitmq_cluster']['user']
  group node['rabbitmq_cluster']['group']
  mode '0644'
  variables(
    configure_ssl: configure_ssl,
    certs_dir: node['rabbitmq_cluster']['certs_dir'],
    admin_user_name: admin_user_name,
    admin_user_password: admin_user_password,
    cluster_id: unique_id
  )
  action :create
  notifies :restart, 'service[rabbitmq-server]', :immediately
end

template "#{node['rabbitmq_cluster']['config_dir']}/rabbitmq-env.conf" do
  source 'rabbitmq-env.conf.erb'
  owner node['rabbitmq_cluster']['user']
  group node['rabbitmq_cluster']['group']
  mode '0644'
  variables(
    fqdn: "#{hostname}.#{domain}"
  )
  action :create
  notifies :restart, 'service[rabbitmq-server]', :immediately
end

service 'rabbitmq-server' do
  action [:enable, :start]
end

if node_id.to_i == 1
  ruby_block 'Set primary node ready flag' do
    block do
      require 'mixlib/shellout'

      # Ensure broker startup is complete before announcing readiness to peers.
      cmd = Mixlib::ShellOut.new('rabbitmqctl await_startup')
      cmd.run_command
      cmd.error!

      node.normal['rabbitmq_cluster']['primary_node_ready'] = true
      node.save
      Chef::Log.info('Primary RabbitMQ node marked as ready in Chef Server')
    end
    action :run
  end

  ruby_block 'build service_secret' do
    block do
      require 'base64'
      require 'openssl'
      require 'json'

      secrets = {
        'address'      => "#{hostname}.#{domain}",
        'address_port' => "#{hostname}.#{domain}:#{port}",
        'port'         => port.to_s,
        'username'     => admin_user_name,
        'password'     => admin_user_password
      }

      if configure_ssl
        # Certs were generated by the ssl_certs resource earlier this run.
        ca_pem   = ::File.read(node['rabbitmq_cluster']['certs_dir'] + '/ca.crt')
        cert_pem = ::File.read(node['rabbitmq_cluster']['certs_dir'] + '/server.crt')
        key_pem  = ::File.read(node['rabbitmq_cluster']['certs_dir'] + '/server.key')

        secrets['cacert']  = Base64.strict_encode64(ca_pem)
        secrets['cert']    = Base64.strict_encode64(cert_pem)
        secrets['key']     = Base64.strict_encode64(key_pem)
      end
      node.run_state['service_secret'] = secrets
    end
  end

  file '/etc/cinc/service_secret.json' do
    owner     'root'
    group     'root'
    mode      '0600'
    sensitive true
    content   lazy { JSON.pretty_generate(node.run_state['service_secret']) }
    action    :create
  end
end

if node_id.to_i > 1
  ruby_block 'Wait for primary node to be ready' do
    block do
      require 'chef/search/query'

      query = Chef::Search::Query.new
      max_iterations = 30
      iteration_timeout = 10
      iteration = 0
      primary_ready = false

      Chef::Log.info("Waiting for primary RabbitMQ node (node_id=1) to be ready...")

      until primary_ready || iteration >= max_iterations
        iteration += 1
        search_result = query.search(
          :node,
          "roles:rabbitmq_cluster AND rabbitmq_cluster_primary_node_ready:true AND metadata_rabbitmq_cluster_unique_id:#{unique_id} AND metadata_rabbitmq_cluster_node_id:1"
        )

        Chef::Log.info("Iteration #{iteration}/#{max_iterations}: Searching for ready primary RabbitMQ node")

        unless search_result.first.empty?
          primary_ready = true
          Chef::Log.info("Primary RabbitMQ node is ready. Proceeding with cluster join.")
        end

        unless primary_ready
          Chef::Log.warn("Primary node not ready yet, waiting #{iteration_timeout} seconds...")
          sleep iteration_timeout unless iteration >= max_iterations
        end
      end

      unless primary_ready
        raise "Timeout: Primary RabbitMQ node (node_id=1) did not become ready after #{max_iterations} iterations"
      end
    end
    action :run
  end

  ruby_block "Populate RabbitMQ nodes data" do
    block do
      cluster_nodes = node.run_state['rabbitmq_cluster_nodes']
      Chef::Log.info("Discovered cluster nodes: #{cluster_nodes}")
      primary_node = cluster_nodes.find { |n| n.is_a?(Hash) && n['node_id'].to_s == '1' }
      Chef::Log.info("Primary node details: #{primary_node}")
      fqdn = "#{primary_node['hostname']}.#{primary_node['domain']}"
      node.run_state['primary_node'] = fqdn
      Chef::Log.info("Primary RabbitMQ node: #{fqdn}")
    end
    action :run
  end

  bash 'Populate Cluster Data' do
    user node['rabbitmq_cluster']['user']
    group node['rabbitmq_cluster']['group']
    code lazy { <<-EOH
      rabbitmqctl stop_app
      rabbitmqctl join_cluster rabbit@#{node.run_state['primary_node']}
      rabbitmqctl start_app
    EOH
    }
    not_if { File.exist?("#{node['rabbitmq_cluster']['config_dir']}/.cluster_joined") }
  end

  file "#{node['rabbitmq_cluster']['config_dir']}/.cluster_joined" do
    content lazy {"Joined cluster with primary node #{node.run_state['primary_node']}"}
    owner node['rabbitmq_cluster']['user']
    group node['rabbitmq_cluster']['group']
    mode '0644'
    action :create
  end
end

if node['platform_family'] == 'rhel'
  execute 'Open RabbitMQ ports in firewall' do
    command <<-EOF
    firewall-cmd --permanent --add-port=#{port}/tcp
    firewall-cmd --permanent --add-port=1#{port}/tcp
    firewall-cmd --reload
    EOF
    action :run
    only_if { `systemctl is-active firewalld`.chomp == 'active' }
  end
end
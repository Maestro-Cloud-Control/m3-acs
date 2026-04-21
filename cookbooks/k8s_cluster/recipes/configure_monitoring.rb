node_id = node['metadata']['k8s_cluster']['node_id']
hostname = node['metadata']['k8s_cluster']['hostname']
domain = node['metadata']['k8s_cluster']['domain']

# Set monitoring attributes for beats agents
node.normal['monitoring']['server_name'] = node['metadata']['k8s_cluster']['monitoring_server']
node.force_override['monitoring']['service_agent_name'] = "k8s-#{node_id}"
node.normal['monitoring']['ssl_enabled'] = true
node.save

include_recipe 'elastic_stack_cluster::install_repos'
include_recipe 'elastic_stack_cluster::install_filebeat'
include_recipe 'elastic_stack_cluster::install_metricbeat'
include_recipe 'elastic_stack_cluster::install_auditbeat'
include_recipe 'elastic_stack_cluster::install_heartbeat'

# Create Metricbeat RBAC on server1 only
if node_id == 'server1'
	template '/var/lib/rancher/rke2/metricbeat-rbac.yaml' do
		source 'metricbeat-rbac.yaml.erb'
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end

  template '/var/lib/rancher/rke2/metricbeat-secret.yaml' do
    source 'metricbeat-secret.yaml.erb'
    owner 'root'
    group 'root'
    mode '0644'
    action :create
  end

  execute 'Apply metricbeat rbac' do
    command '/var/lib/rancher/rke2/bin/kubectl --kubeconfig /etc/rancher/rke2/rke2.yaml apply -f /var/lib/rancher/rke2/metricbeat-rbac.yaml'
  end

  execute 'Apply metricbeat secret' do
    command '/var/lib/rancher/rke2/bin/kubectl --kubeconfig /etc/rancher/rke2/rke2.yaml apply -f /var/lib/rancher/rke2/metricbeat-secret.yaml'
  end
end

# server1 only: fetch the service-account token from k8s, persist to node attrs and run_state
ruby_block 'Fetch metricbeat token' do
  block do
    cmd = Mixlib::ShellOut.new(
      '/var/lib/rancher/rke2/bin/kubectl --kubeconfig /etc/rancher/rke2/rke2.yaml ' \
      "-n kube-system get secret metricbeat-token -o jsonpath='{.data.token}' | base64 --decode"
    )
    cmd.run_command
    token = cmd.stdout.strip
    raise 'metricbeat token not ready yet' if token.empty?

    # write to run_state so lazy{} template variables on this same run resolve correctly
    node.run_state['monitoring'] ||= {}
    node.run_state['monitoring']['metricbeat_token'] = token
    node.normal['monitoring']['metricbeat_token']     = token
    node.normal['monitoring']['metricbeat_token_set'] = 'true'
    node.save
    Chef::Log.info("Metricbeat token stored: #{token[0..5]}...#{token[-5..-1]}")
    File.write('/var/lib/rancher/rke2/metricbeat-token', token)
  end
  retries 12
  retry_delay 5
  only_if { node_id == 'server1' }
  action :run
end

# all nodes except server1 and haproxy: wait until server1 has published the token, then pull it
ruby_block 'Get monitoring token from server1' do
  block do
    require 'chef/search/query'
    unique_id = node['metadata']['k8s_cluster']['unique_id']
    query       = Chef::Search::Query.new
    tries       = 0
    token_ready = nil
    server1_node = nil

    until token_ready == 'true' || tries >= 30
      Chef::Log.info("Waiting for server1 metricbeat token... (attempt #{tries + 1}/30)")
      result = query.search(
        :node,
        "roles:k8s_cluster AND metadata_k8s_cluster_unique_id:#{unique_id} " \
        'AND metadata_k8s_cluster_node_id:server1 AND monitoring_metricbeat_token_set:true'
      )
      candidates = result.first rescue []
      unless candidates.empty?
        server1_node = candidates.first
        token_ready  = server1_node['monitoring']['metricbeat_token_set']
      end
      sleep 10 unless token_ready == 'true'
      tries += 1
    end

    raise 'Node server1 readiness check timed out.' if token_ready != 'true'
    Chef::Log.info('Node server1 ready. Token retrieved.')
    node.run_state['monitoring'] ||= {}
    node.run_state['monitoring']['metricbeat_token'] = server1_node['monitoring']['metricbeat_token']
  end
  not_if { node_id == 'server1' || node_id == 'haproxy' }
  action :run
end

# Enable kubernetes module for Metricbeat
execute 'Enable metricbeat kubernetes module' do
  command 'metricbeat modules enable kubernetes'
  not_if "metricbeat modules list | awk '/Enabled:/, /Disabled:/' | grep -w kubernetes"
end

# Configure Metricbeat Kubernetes module
template '/etc/metricbeat/modules.d/kubernetes.yml' do
  source 'metricbeat-kubernetes.yml.erb'
  owner 'root'
  group 'root'
  mode '0644'
  notifies :restart, 'service[metricbeat]', :delayed
end


case node_id
when /^server\d+$/
  # Filebeat config
  template '/etc/filebeat/inputs.d/rke2.yml' do
    source 'inputs/filebeat/log.yml.erb'
    cookbook 'elastic_stack_cluster'
    owner 'root'
    group 'root'
    mode '0600'
    variables(
      log_paths: ['/var/log/*'],
      event_dataset: 'rke2'
    )
    notifies :restart, 'service[filebeat]', :delayed
  end

  # Heartbeat: kube-apiserver health check (HTTPS /healthz on port 6443)
  template '/etc/heartbeat/monitors.d/k8s-api.yml' do
    source 'monitors/heartbeat/http.yml.erb'
    cookbook 'elastic_stack_cluster'
    owner 'root'
    group 'root'
    mode '0644'
    variables lazy {
      {
        monitor_id:            "kube-apiserver-#{node_id}",
        monitor_name:          "K8s Node-#{node_id} kube-apiserver Port Check",
        schedule:              '@every 30s',
        urls:                  ["https://#{hostname}.#{domain}:6443/healthz"],
        expected_status:       [200],
        ssl_enabled:           true,
        ssl_ca:                '/var/lib/rancher/rke2/agent/server-ca.crt',
        bearer_token:          node.run_state['monitoring']['metricbeat_token'],
        timeout:               '10s'
      }
    }
    notifies :restart, 'service[heartbeat-elastic]', :delayed
  end

  # Heartbeat: kubelet health check (HTTPS /healthz on port 10250)
  template '/etc/heartbeat/monitors.d/kubelet.yml' do
    source 'monitors/heartbeat/http.yml.erb'
    cookbook 'elastic_stack_cluster'
    owner 'root'
    group 'root'
    mode '0644'
    variables lazy {
      {
        monitor_id:            "kubelet-#{node_id}",
        monitor_name:          "K8s Node-#{node_id} kubelet Port Check",
        schedule:              '@every 30s',
        urls:                  ["https://#{hostname}.#{domain}:10250/healthz"],
        expected_status:       [401,403],
        ssl_enabled:           true,
        ssl_ca:                '/var/lib/rancher/rke2/agent/server-ca.crt',
        ssl_certificate:       '/var/lib/rancher/rke2/agent/client-kubelet.crt',
        ssl_key:               '/var/lib/rancher/rke2/agent/client-kubelet.key',
        timeout:               '10s'
      }
    }
    notifies :restart, 'service[heartbeat-elastic]', :delayed
  end

when /^worker\d+$/
  # Filebeat config
  template '/etc/filebeat/inputs.d/rke2.yml' do
    source 'inputs/filebeat/log.yml.erb'
    cookbook 'elastic_stack_cluster'
    owner 'root'
    group 'root'
    mode '0600'
    variables(
      log_paths: ['/var/log/*'],
      event_dataset: 'rke2'
    )
    notifies :restart, 'service[filebeat]', :delayed
  end

  # Heartbeat: kubelet health check (HTTPS /healthz on port 10250)
  template '/etc/heartbeat/monitors.d/kubelet.yml' do
    source 'monitors/heartbeat/http.yml.erb'
    cookbook 'elastic_stack_cluster'
    owner 'root'
    group 'root'
    mode '0644'
    variables lazy {
      {
        monitor_id:            "kubelet-#{node_id}",
        monitor_name:          "K8s Node-#{node_id} kubelet Port Check",
        schedule:              '@every 30s',
        urls:                  ["https://#{hostname}.#{domain}:10250/healthz"],
        expected_status:       [401,403],
        ssl_enabled:           true,
        ssl_ca:                '/var/lib/rancher/rke2/agent/server-ca.crt',
        ssl_certificate:       '/var/lib/rancher/rke2/agent/client-kubelet.crt',
        ssl_key:               '/var/lib/rancher/rke2/agent/client-kubelet.key',
        timeout:               '10s'
      }
    }
    notifies :restart, 'service[heartbeat-elastic]', :delayed
  end

when "haproxy"
  # Filebeat config
  template '/etc/filebeat/inputs.d/haproxy.yml' do
    source 'inputs/filebeat/log.yml.erb'
    cookbook 'elastic_stack_cluster'
    owner 'root'
    group 'root'
    mode '0600'
    variables(
      log_paths: ['/var/log/haproxy.log'],
      event_dataset: 'haproxy'
    )
    notifies :restart, 'service[filebeat]', :delayed
  end
end
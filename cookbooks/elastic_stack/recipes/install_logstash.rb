#
# Cookbook:: elastic_stack
# Recipe:: install_logstash
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# Install Logstash
package 'logstash' do
  action :install
end

group 'elasticsearch' do
  append true
  members ['logstash']
  action :modify
end

if node['platform_family'] == 'rhel'  
  systemd_unit 'logstash.service' do
    content({
      Unit: {
        Description: 'logstash',
        After: 'network.target'
      },
      Service: {
        Type: 'simple',
        User: 'logstash',
        Group: 'logstash',
        Home: '/usr/share/logstash',
        EnvironmentFile: ['-/etc/default/logstash', '-/etc/sysconfig/logstash'],
        ExecStart: '/usr/share/logstash/bin/logstash "--path.settings" "/etc/logstash"',
        Restart: 'always',
        RestartSec: 5,
        WorkingDirectory: '/',
        Nice: 19,
        LimitNOFILE: 16384,
        TimeoutStartSec: 120,
        TimeoutStopSec: 'infinity'
      },
      Install: {
        WantedBy: 'multi-user.target'
      }
    })
    action [:create, :enable]
    notifies :restart, 'service[logstash]', :delayed
  end
end

template '/etc/logstash/conf.d/02-beats-input.conf' do
  source '02-beats-input.conf.erb'
  owner 'root'
  group 'root'
  mode '0644'
  notifies :restart, 'service[logstash]', :immediately
end

template '/etc/logstash/conf.d/30-elasticsearch-output.conf' do
  source '30-elasticsearch-output.conf.erb'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    logstash_password: node['metadata']['elastic_stack']['logstash_password']
  )
  sensitive true
  notifies :restart, 'service[logstash]', :immediately
end

service 'logstash' do
  action [:enable, :start]
  ignore_failure true
end

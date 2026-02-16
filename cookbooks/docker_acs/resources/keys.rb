unified_mode true

action_class do
  include Eporch2::Helpers
end

action :get do
  file node['docker_acs']['cert_path'] do
    content node['metadata']['docker']['node_certificate']
    mode '600'
    only_if { !::File.exist?(node['docker_acs']['cert_path']) }
  end

  file node['docker_acs']['key_path'] do
    content node['metadata']['docker']['node_private_key']
    mode '600'
    only_if { !::File.exist?(node['docker_acs']['key_path']) }
  end

  file node['docker_acs']['ca_path'] do
    content node['metadata']['docker']['project_certificate']
    mode '600'
    only_if { !::File.exist?(node['docker_acs']['ca_path']) }
  end
end

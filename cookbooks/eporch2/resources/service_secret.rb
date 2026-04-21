provides :service_secret
unified_mode true

property :path, String, default: '/etc/cinc/service_secret.json',
         description: 'Destination path for the secret JSON file'
property :secrets, Hash, required: true,
         description: 'Key-value pairs to write as JSON'
property :owner, String, default: 'root'
property :group, String, default: 'root'
property :mode,  String, default: '0600'

action :create do
  file new_resource.path do
    owner     new_resource.owner
    group     new_resource.group
    mode      new_resource.mode
    sensitive true
    content   lazy { JSON.pretty_generate(new_resource.secrets) }
    action    :create
  end
end

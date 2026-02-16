if node.role?('mongodb_primary')
  chef_sleep 'pausefor10m' do
    seconds 60
  end
  node.override['mongodb']['role'] = 'primary'
  include_recipe 'mongodb_replication::install_db'
  include_recipe 'mongodb_replication::secure_db'
  include_recipe 'mongodb_replication::networking_db'
  include_recipe 'mongodb_replication::replicate_db'
end

if node.role?('mongodb_secondary')
  node.override['mongodb']['role'] = 'secondary'
  include_recipe 'mongodb_replication::install_db'
  include_recipe 'mongodb_replication::secure_db'
  include_recipe 'mongodb_replication::networking_db'
end

if node.role?('mongodb_arbiter')
  node.override['mongodb']['role'] = 'arbiter'
  include_recipe 'mongodb_replication::install_db'
  include_recipe 'mongodb_replication::secure_db'
  include_recipe 'mongodb_replication::networking_db'
end

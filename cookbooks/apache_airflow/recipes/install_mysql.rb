mysql_service 'default' do
  version '8.0'
  bind_address '0.0.0.0'
  port '3306'
  data_dir '/data'
  initial_root_password node['metadata']['apache_airflow']['mysql_root_password']
  action [:create, :start]
end

ruby_block 'wait for service start' do
  block do
    sleep(50)
  end
  action :run
end

mysql_client 'default' do
  action :create
end

mysql_database 'airflow_db' do
  host          'localhost'
  user          'root'
  # encoding      'utf8'
  # collation     'utf8mb4_unicode_ci'
  password      node['metadata']['apache_airflow']['mysql_root_password']
  action        [:create]
end

mysql_user 'airflow_user' do
  password      node['metadata']['apache_airflow']['mysql_user_password']
  database_name 'airflow_db'
  host          '%'
  action        [:create, :grant]
end

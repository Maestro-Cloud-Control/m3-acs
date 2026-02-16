python_version = `python3 -V | cut -d ' ' -f 2`
# version = node['languages']['python']['version'].split('.')
version = python_version.split('.')
version.pop
node.default['python']['version'] = version.join('.')

log "Node python version: #{node['python']['version']}" do
  level :info
end

http_code = `curl -s -o /dev/null -w "%{http_code}" https://pypi.org/`
node.default['http_code'] = http_code

log "Source URL returned code: #{http_code}" do
  level :info
end

log 'Standard installation...' do
  level :info
  only_if { http_code.include?('200') }
end

log "Node python version: #{node['python']['version']}" do
  level :info
  only_if { http_code.include?('200') }
end

user 'airflow' do
  shell '/sbin/nologin'
end

directory node['airflow']['dir'] do
  owner 'airflow'
  group 'airflow'
  mode '0755'
  action :create
end

execute 'install airflow' do
  command 'pip install --ignore-installed blinker ' \
  "apache-airflow==#{node['airflow']['version']} " \
  '--constraint \'https://raw.githubusercontent.com/apache/airflow/' \
  "constraints-#{node['airflow']['version']}/constraints-#{node['python']['version']}.txt\' ;" \
  'pip install mysqlclient'
  cwd node['airflow']['dir']
  action :run
  only_if { http_code.include?('200') }
  not_if "pip show apache-airflow"
end

log 'Storage installation...' do
  level :info
  not_if { http_code.include?('200') }
end

remote_file "#{Chef::Config['file_cache_path']}/airflow.zip" do
  source node['metadata']['common']['storage_url'] + node['airflow']['bin_path']
  owner 'root'
  group 'root'
  mode '0755'
  action :create
  not_if { http_code.include?('200') }
end

archive_file "#{Chef::Config['file_cache_path']}/airflow.zip" do
  destination node['airflow']['dir']
  owner 'airflow'
  # overwrite true
  action :extract
  not_if { http_code.include?('200') }
end

execute 'install python modules' do
  command 'pip install --no-index --find-links=./airflow_dist ' \
  'apache-airflow --constraint ./airflow_dist/constraints-3.10.txt; ' \
  'pip install --no-index --find-links=./airflow_dist/mysqlclient mysqlclient'
  cwd node['airflow']['dir']
  action :run
  not_if { http_code.include?('200') }
  not_if "pip show apache-airflow"
end

# execute 'get config' do
#   command 'airflow config list'
#   action :run
# end

execute 'configure airflow user' do
  command "export AIRFLOW__DATABASE__SQL_ALCHEMY_CONN=\"mysql+mysqldb://airflow_user:#{node['metadata']['apache_airflow']['mysql_user_password']}@localhost:3306/airflow_db\"; " \
  "export AIRFLOW_HOME=#{node['airflow']['dir']}; " \
  'airflow db init; ' \
  'airflow connections create-default-connections; ' \
  'airflow users create ' \
  "--username #{node['airflow']['admin']['user']} " \
  "--firstname #{node['airflow']['admin']['firstname']} " \
  "--lastname #{node['airflow']['admin']['lastname']} " \
  "--password #{node['airflow']['admin']['pass']} " \
  '--role Admin ' \
  "--email #{node['airflow']['admin']['mail']}; " \
  "chown -R airflow:airflow #{node['airflow']['dir']}"
  action :run
  not_if "mysql -e 'use airflow_db; select username FROM ab_user;' |grep #{node['airflow']['admin']['user']}"
end


systemd_unit 'airflow-webserver.service' do
  content({ Unit: {
            Description: 'Airflow webserver daemon',
            Requires: 'network.target mysql.service',
            After: 'network.target mysql.service',
          },
          Service: {
            Type: 'simple',
            User: 'airflow',
            ExecStart: "/bin/bash -c \'export AIRFLOW_HOME=#{node['airflow']['dir']} ; \
export AIRFLOW__DATABASE__SQL_ALCHEMY_CONN=\"mysql+mysqldb://airflow_user:#{node['metadata']['apache_airflow']['mysql_user_password']}@localhost:3306/airflow_db\"; \
airflow db init; \
airflow connections create-default-connections; \
airflow webserver  -p #{node['airflow']['port']}\'",
            ExecReload: '/bin/kill -s HUP $MAINPID',
            ExecStop: '/bin/kill -s TERM $MAINPID',
            Restart: 'on-abnormal',
          },
          Install: {
            WantedBy: 'multi-user.target',
          } })
  action [:create, :enable, :start]
end

systemd_unit 'airflow-scheduler.service' do
  content({ Unit: {
            Description: 'Airflow scheduler daemon',
            Requires: 'network.target mysql.service',
            After: 'network.target mysql.service',
          },
          Service: {
            Type: 'simple',
            User: 'airflow',
            ExecStart: "/bin/bash -c \'export AIRFLOW_HOME=#{node['airflow']['dir']} ; \
export AIRFLOW__DATABASE__SQL_ALCHEMY_CONN=\"mysql+mysqldb://airflow_user:#{node['metadata']['apache_airflow']['mysql_user_password']}@localhost:3306/airflow_db\"; \
airflow db init; \
airflow connections create-default-connections; \
airflow scheduler\'",
            ExecReload: '/bin/kill -s HUP $MAINPID',
            ExecStop: '/bin/kill -s TERM $MAINPID',
            Restart: 'on-abnormal',
          },
          Install: {
            WantedBy: 'multi-user.target',
          } })
  action [:create, :enable, :start]
end

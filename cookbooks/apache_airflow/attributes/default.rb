default['airflow']['version'] = '2.9.3'
default['airflow']['bin_path'] = "/paas-storage/airflow/airflow-#{node['airflow']['version']}-dist.tar.gz"
default['airflow']['dir'] = '/opt/airflow'

default['airflow']['admin']['user'] = 'admin'
default['airflow']['admin']['pass'] = lazy { node['metadata']['apache_airflow']['login_password'] }
default['airflow']['admin']['firstname'] = 'admin'
default['airflow']['admin']['lastname'] = 'admin'
default['airflow']['admin']['mail'] = 'admin@ad.min'
default['airflow']['port'] = '8080'

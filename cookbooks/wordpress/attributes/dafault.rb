release = default['wordpress']['release'] = '6.4.3'

default['apache']['listen_ports'] = '81'
default['apache2']['dir'] = '/var/www/html'
default['apache2']['conf_file'] = '/etc/apache2/sites-available/apache_app.conf'

default['mysql']['host'] = 'localhost'
default['mysql']['script_create_table'] = ''

default['metadata']['lamp']['mysql_username'] = 'wordpressuser'
default['metadata']['lamp']['mysql_user_password'] = 'Pass-123'
default['metadata']['lamp']['mysql_db_name'] = 'wordpress'
default['mysql']['host_permission'] = 'localhost'                                # 'localhost' or '%'

default['wordpress']['source'] = "https://wordpress.org/wordpress-#{release}.tar.gz"
default['wordpress']['bin_path'] = "/paas-storage/wordpress/wordpress-#{release}.tar.gz"


default['prometheus']['version'] = '3.5.0'
default['prometheus']['user'] = 'prometheus'
default['prometheus']['group'] = 'prometheus'
default['prometheus']['url'] = "https://github.com/prometheus/prometheus/releases/download/v#{default['prometheus']['version']}/prometheus-#{default['prometheus']['version']}.linux-amd64.tar.gz"
default['prometheus']['tar'] = "/tmp/prometheus-#{default['prometheus']['version']}.linux-amd64.tar.gz"
default['prometheus']['ui_user'] = 'admin'
default['prometheus']['ssl_dir'] = '/etc/prometheus/ssl'


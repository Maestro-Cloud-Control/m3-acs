packages = %w(
  python3-venv
  pip
)

package packages do
  options '--assume-yes'
  action :install
end

execute 'install python modules' do
  command 'pip install bareos-restapi; ' \
  'pip install gunicorn'
  action :run
  # not_if  { node['python']['venv']['status'] == 'created' }
end

node.normal['python']['venv']['status'] = 'created'

systemd_unit 'bareos_restapi.service' do
  content({ Unit: {
            After: 'network.target',
          },
          Service: {
            Type: 'simple',
            User: 'bareos',
            WorkingDirectory: "#{node['bareos']['cript_dir']}",
            ExecStart: 'gunicorn bareos_restapi:app -w 2 -b 0.0.0.0:8000 -k uvicorn.workers.UvicornWorker --log-file /var/log/bareos/guvicorn_error.log --log-level info --access-logfile /var/log/bareos/guvicorn_access.log',
            ExecReload: '/bin/kill -s HUP $MAINPID',
            ExecStop: '/bin/kill -s TERM $MAINPID',
          },
          Install: {
            WantedBy: 'multi-user.target',
          } })
  action [:create, :enable]
end

template "#{node['bareos']['cript_dir']}/api.ini" do
  source 'api.ini.erb'
  sensitive true
  action :create
  notifies :restart, 'service[bareos_restapi]'
end

service 'bareos_restapi' do
  supports restart: true, reload: false, status: true
  action   [:start]
end

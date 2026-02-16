bash 'install_GPG_key' do
  code <<-EOH
  wget -qO - https://www.mongodb.org/static/pgp/server-#{node['mongodb']['version']}.asc | sudo apt-key add -
  sudo apt-get install gnupg -y
  echo "deb [ arch=amd64,arm64 ] https://repo.mongodb.org/apt/ubuntu $(cat /etc/lsb-release | grep CODENAME | cut -d \'=\' -f 2)/mongodb-org/#{node['mongodb']['version']} multiverse" | sudo tee /etc/apt/sources.list.d/mongodb-org-6.0.list
  EOH
  action :run
end

apt_update 'update_all' do
  ignore_failure true
  action :update
end

package 'mongodb-org' do
  action :install
end

service 'mongod' do
  action [:start, :enable]
end

chef_sleep 'pausefor10s' do
  seconds 10
end
apt_update 'update' do
  ignore_failure true
  action :update
end

packages = %w(
  build-essential
  default-libmysqlclient-dev
  pkg-config
  python3-dev
  python3-pip
  python3-virtualenv
)

package packages do
  action :install
end

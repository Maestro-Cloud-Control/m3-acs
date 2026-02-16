packages = %w(
  apt-transport-https
  ca-certificates
  curl
  debian-archive-keyring
  lsb-release
  openssh-server
  software-properties-common
  tzdata
  # gitlab-ce
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe systemd_service('gitlab-runsvdir') do
  it { should be_installed }
  it { should be_enabled }
  it { should be_running }
end

describe port(80) do
  it { should be_listening }
end

describe http('http://localhost:/users/sign_in') do
  its('status') { should cmp 200 }
end
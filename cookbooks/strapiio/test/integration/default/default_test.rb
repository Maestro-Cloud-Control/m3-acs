packages = %w(
  nodejs
  libnode-dev
  npm
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

packages = %w(
  sqlite3
  sqlite3-doc
  libsqlite3-dev
)

packages.each do |package|
  describe package(package) do
    it { should be_installed }
  end
end

describe command('sqlite3 --version') do
  its('exit_status') { should eq 0 }
end
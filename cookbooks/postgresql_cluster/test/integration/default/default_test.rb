# InSpec test for PostgreSQL cluster

describe package('postgresql-14') do
  it { should be_installed }
end

describe service('postgresql') do
  it { should be_enabled }
  it { should be_running }
end

describe port(5432) do
  it { should be_listening }
end

describe file('/etc/postgresql/14/main/postgresql.conf') do
  it { should exist }
  it { should be_owned_by 'postgres' }
end

describe file('/etc/postgresql/14/main/pg_hba.conf') do
  it { should exist }
  it { should be_owned_by 'postgres' }
end

describe command('sudo -u postgres psql -c "SELECT version();"') do
  its('exit_status') { should eq 0 }
  its('stdout') { should match(/PostgreSQL 14/) }
end

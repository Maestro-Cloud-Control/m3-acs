#
# Cookbook:: postgresql_rhel
# Recipe:: install_postgresql
#
# Copyright:: 2025, The Authors, All Rights Reserved.

# # Install PostgreSQL using postgresql cookbook resources
# postgresql_install 'postgresql' do
#   version node['postgresql_rhel']['version']
#   action :install
# end

remote_file '/etc/pki/rpm-gpg/PGDG-RPM-GPG-KEY' do
  source 'https://download.postgresql.org/pub/repos/yum/keys/PGDG-RPM-GPG-KEY-RHEL'
  sensitive true
end

# Add PostgreSQL 14 repository
yum_repository 'PostgreSQL 14' do
  repositoryid 'pgdg14'
  description 'PostgreSQL 14 Repository'
  baseurl 'https://download.postgresql.org/pub/repos/yum/14/redhat/rhel-$releasever-$basearch'
  gpgcheck true
  gpgkey 'file:///etc/pki/rpm-gpg/PGDG-RPM-GPG-KEY'
  enabled true
  action :create
end

# Disable the default PostgreSQL module (RHEL/CentOS AppStream)
execute 'disable PostgreSQL module' do
  command 'dnf module disable -y postgresql'
  not_if 'dnf module list postgresql | grep -q disabled'
  ignore_failure true
  live_stream true
end

package ['wget'] do
  action :install
end

# Disable the default PostgreSQL module (RHEL/CentOS AppStream)
remote_file '/tmp/libicu-60.3-2.el8_1.x86_64.rpm' do
  source 'https://rpmfind.net/linux/almalinux/8.10/BaseOS/x86_64/os/Packages/libicu-60.3-2.el8_1.x86_64.rpm'
  action :create
end

dnf_package 'libicu' do
  source '/tmp/libicu-60.3-2.el8_1.x86_64.rpm'
  action :install
end

# Install PostgreSQL server and client
package ['postgresql14-server', 'postgresql14'] do
  action :install
end

# Initialize the PostgreSQL database
execute 'initialize_postgresql_db' do
  command '/usr/pgsql-14/bin/postgresql-14-setup initdb'
  not_if { ::File.exist?('/var/lib/pgsql/14/data/postgresql.conf') }
end

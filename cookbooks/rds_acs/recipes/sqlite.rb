#
# Cookbook Name:: rds_acs
# Recipe:: sqlite
#
# Copyright 2023
#
# All rights reserved - Do Not Redistribute
#

%w(
  sqlite3
  sqlite3-doc
  libsqlite3-dev
).each do |pkg|
  package pkg do
    action :install
    timeout 1500
  end
end

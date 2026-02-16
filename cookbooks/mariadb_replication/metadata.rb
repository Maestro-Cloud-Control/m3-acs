name 'mariadb_replication'
maintainer ''
maintainer_email ''
license 'All Rights Reserved'
description 'Installs/Configures mariadb_replication'
version '0.1.0'
chef_version '>= 16.0'

# The `issues_url` points to the location where issues for this cookbook are
# tracked.  A `View Issues` link will be displayed on this cookbook's page when
# uploaded to a Supermarket.
#
# issues_url 'https://github.com/<insert_org_here>/mariadb_replication/issues'

# The `source_url` points to the development repository for this cookbook.  A
# `View Source` link will be displayed on this cookbook's page when uploaded to
# a Supermarket.
#
# source_url 'https://github.com/<insert_org_here>/mariadb_replication'
depends 'mariadb', '= 5.4.0'

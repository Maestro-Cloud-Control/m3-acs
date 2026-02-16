name 'sqs_acs'
maintainer 'The Authors'
maintainer_email 'you@example.com'
license 'All Rights Reserved'
description 'Installs/Configures sqs_acs'
version '0.1.0'
chef_version '>= 16.0'

depends 'erlang', '= 8.1.23'
depends 'rabbitmq', '= 5.9.1' 
depends 'yum-epel', '= 4.1.4'
depends 'eporch2'

# The `issues_url` points to the location where issues for this cookbook are
# tracked.  A `View Issues` link will be displayed on this cookbook's page when
# uploaded to a Supermarket.
#
# issues_url 'https://github.com/<insert_org_here>/sqs_acs/issues'

# The `source_url` points to the development repository for this cookbook.  A
# `View Source` link will be displayed on this cookbook's page when uploaded to
# a Supermarket.
#
# source_url 'https://github.com/<insert_org_here>/sqs_acs'

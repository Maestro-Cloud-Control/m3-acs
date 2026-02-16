default['nexus']['user'] = 'nexus'
default['nexus']['group'] = 'nexus'
default['nexus']['home'] = '/opt/nexus'

default['nexus']['sonatype']['home'] = '/opt/sonatype-work'
default['java']['jdk_version'] = 11

nexus_version = default['nexus']['version'] = '3.70.1-02'
java_version = default['java']['jdk_version'] = 11

default['nexus']['download_url'] = "https://download.sonatype.com/nexus/3/nexus-#{nexus_version}-java#{java_version}-unix.tar.gz"

# postgresql_patroni_cluster CHANGELOG

## [1.1.0] - 2026-07-16

### Added

- Added parameter `enable_audit` to terraform templates
- Added pg_audit extension installation and configuration with comprehensive attributes for Debian/Ubuntu systems
- Added pgauditlogtofile configuration for file-based audit logging
- Created dedicated audit log directory
- Added Filebeat configuration to send audit logs to Elasticsearch

## [1.0.0] - 2026-06-30

### Added

- Added changelog to cookbook

# postgresql_14 CHANGELOG

## [1.1.0] - 2026-07-16

### Added

- Added parameter `enable_audit` to terraform templates
- Added pg_audit extension installation and configuration with comprehensive attributes for Debian/Ubuntu systems
- Added pgauditlogtofile configuration for file-based audit logging
- Created dedicated audit log directory
- Added Filebeat configuration to send audit logs to Elasticsearch

### Changed

- Restructured pg_audit attributes under `node['postgresql']['pgaudit']` namespace
- Updated postgresql.conf template with proper pg_audit and pgauditlogtofile settings
- Modified shared_preload_libraries to include pgaudit and pgauditlogtofile extensions

### Fixed

- Removed duplicate pgaudit_log_filename attributes in default.rb
- Fixed pg_audit configuration template variables

## [1.0.0] - 2026-06-30

### Added

- Added monitoring recipe

## [0.9.9] - 2026-06-27

### Added

- Added new backup script

## [0.9.8] - 2026-06-19

### Fixed

- Fixed SSL certificates creation

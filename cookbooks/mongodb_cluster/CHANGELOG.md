# mongodb_cluster CHANGELOG

## [0.2.0] - 2026-07-22

### Added

- Added support for Percona Server for MongoDB as an alternative to MongoDB Community Edition
- New attribute `default['mongodb']['use_percona']` to toggle between MongoDB and Percona
- Percona-specific version attributes: `default['mongodb']['percona']['version']` and `default['mongodb']['percona']['minor_version']`
- Automatic repository setup for Percona packages on Debian/Ubuntu and RHEL/Fedora
- Comprehensive documentation in PERCONA_SETUP.md
- Configuration examples in EXAMPLES.md
- Support for Percona Server for MongoDB 8.0.x

### Changed

- Updated install_mongo.rb recipe to conditionally install MongoDB or Percona based on attribute
- Improved package installation logic for both distributions
- Enhanced cluster deployment to work with both MongoDB and Percona

### Fixed

- Added lsb-release package dependency for Debian/Ubuntu systems

## [0.1.0] - 2026-06-30

### Added

- Added changelog to cookbook

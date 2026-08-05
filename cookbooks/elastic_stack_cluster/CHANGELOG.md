# elastic_stack_cluster CHANGELOG

## [1.0.3] - 2026-07-24

### Changed

- Improve monitoring node discover procedure, reduce sleep time before each try

## [1.0.2] - 2026-07-16

### Changed

- `templates/inputs/filebeat/log.yml.erb` now supports optional `rename_fields` variable — when provided, appends a `rename` processor block to the generated Filebeat input config

## [1.0.1] - 2026-07-06

### Added

- Added metricbeat template for Vault/OpenBao

### Changed

- `templates/inputs/filebeat/log.yml.erb` now supports optional `drop_fields` variable — when provided, appends a `drop_fields` processor block to the generated Filebeat input config

## [1.0.0] - 2026-06-30

### Added

- Added changelog to cookbook

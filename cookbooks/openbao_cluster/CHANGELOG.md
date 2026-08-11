# openbao_cluster CHANGELOG

## [1.1.1] - 2026-07-06

### Added

- Enabled file audit device in `initialize_openbao.rb`: `bao audit enable file file_path=/var/log/openbao/audit.log` (runs once during cluster initialization)
- Added audit log directory and pre-created `audit.log` (owner `openbao:openbao`, mode `0640`) in `configure_openbao.rb` so OpenBao can write to the file from first start
- Added `logrotate_unit 'openbao-audit'` in `configure_monitoring.rb`: daily rotation, 30-day retention, `copytruncate` (required because OpenBao holds the file descriptor open), gzip compression, date extension
- Added Filebeat input in `configure_monitoring.rb` to ship `audit.log` (JSON format) to Elasticsearch with `event.dataset: openbao.audit`


## [1.1.0] - 2026-07-01

### Added

- Added Prometheus telemetry stanza to `config.hcl.erb`: `prometheus_retention_time = 30s`, `unauthenticated_metrics_access = false`
- Added `metrics-read` OpenBao policy and dedicated metrics token creation in `initialize_openbao.rb` (orphan, no-default-policy, no TTL)
- Added Metricbeat Prometheus module configuration in `configure_monitoring.rb` — scrapes `/v1/sys/metrics` using bearer token from `/etc/openbao/tokens/metrics_token`
- Added `unauthenticated_metrics_access` attribute to `attributes/default.rb` (default: false)

## [1.0.0] - 2026-06-30

### Added

- Added changelog to cookbook

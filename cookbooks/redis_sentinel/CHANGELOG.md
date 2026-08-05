# redis_sentinel CHANGELOG

## [1.1.0] - 2026-07-01

### Added

- Added optional HAProxy support (`recipes/setup_haproxy.rb`, `attributes/haproxy.rb`, `templates/haproxy.cfg.erb`)
- HAProxy node is deployed when `setup_haproxy=true` metadata flag is set (`node_id=haproxy`)
- Redis backend uses TCP health checks (`AUTH` + `INFO replication role:master`) to automatically route traffic to the current master after Sentinel failover
- Sentinel backend proxies all nodes for client discovery
- Updated Terraform templates (AWS unified, VMware) with `setup_haproxy`, `haproxy_shape`, and `haproxy_subnet_id` variables

## [1.0.0] - 2026-06-30

### Added

- Added changelog to cookbook

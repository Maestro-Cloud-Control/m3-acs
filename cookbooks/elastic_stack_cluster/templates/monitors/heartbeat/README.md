# Heartbeat Monitors Templates

This directory contains templates for creating Heartbeat monitors in your service cookbooks.

## Directory Structure

```
templates/monitors/heartbeat/
├── http.yml.erb      # HTTP/HTTPS monitoring
├── tcp.yml.erb       # TCP port monitoring  
├── icmp.yml.erb      # ICMP ping monitoring
```

## Usage in Service Cookbooks

### Example: HTTP Monitor for Redis

In your service cookbook (e.g., `redis_sentinel/recipes/configure_monitoring.rb`):

```ruby
# Create HTTP health check monitor for Redis
template '/etc/heartbeat/monitors.d/redis-http.yml' do
  source 'monitors/heartbeat/http.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: 'redis-http-health',
    monitor_name: 'Redis HTTP Health Check',
    schedule: '@every 30s',
    urls: ["http://localhost:6379/health"],
    expected_status: [200],
    ssl_enabled: false,
    timeout: '5s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end
```

### Example: TCP Monitor for PostgreSQL

```ruby
# Create TCP port monitor for PostgreSQL
template '/etc/heartbeat/monitors.d/postgresql-tcp.yml' do
  source 'monitors/heartbeat/tcp.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: 'postgresql-tcp-port',
    monitor_name: 'PostgreSQL Port Check',
    schedule: '@every 30s',
    hosts: ["localhost:5432"],
    ssl_enabled: true,
    ssl_ca: '/etc/postgresql/ssl/ca.crt',
    timeout: '3s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end
```

### Example: ICMP Ping Monitor

```ruby
# Create ICMP ping monitor
template '/etc/heartbeat/monitors.d/service-ping.yml' do
  source 'monitors/heartbeat/icmp.yml.erb'
  cookbook 'elastic_stack_cluster'
  owner 'root'
  group 'root'
  mode '0644'
  variables(
    monitor_id: 'service-icmp-ping',
    monitor_name: 'Service Ping Check',
    schedule: '@every 10s',
    hosts: ['10.0.1.100', '10.0.1.101'],
    wait: '1s',
    timeout: '2s'
  )
  notifies :restart, 'service[heartbeat-elastic]', :delayed
end
```

## Template Variables

### HTTP Monitor (http.yml.erb)

| Variable | Required | Description | Example |
|----------|----------|-------------|---------|
| `monitor_id` | Yes | Unique monitor identifier | `redis-http-health` |
| `monitor_name` | Yes | Human-readable name | `Redis HTTP Health Check` |
| `schedule` | No | Check frequency | `@every 30s` (default) |
| `urls` | Yes | Array of URLs to check | `["http://localhost:8080"]` |
| `expected_status` | No | Expected HTTP status codes | `[200]` (default) |
| `check_response_body` | No | Expected response body patterns | `["OK", "healthy"]` |
| `ssl_enabled` | No | Enable SSL/TLS | `true`/`false` |
| `ssl_ca` | No | CA certificate path | `/etc/ssl/ca.crt` |
| `ssl_certificate` | No | Client certificate | `/etc/ssl/client.crt` |
| `ssl_key` | No | Client key | `/etc/ssl/client.key` |
| `ssl_verification_mode` | No | SSL verification mode | `certificate` (default) |
| `username` | No | HTTP Basic Auth username | `admin` |
| `password` | No | HTTP Basic Auth password | `secret` |
| `timeout` | No | Request timeout | `5s` |

### TCP Monitor (tcp.yml.erb)

| Variable | Required | Description | Example |
|----------|----------|-------------|---------|
| `monitor_id` | Yes | Unique monitor identifier | `postgresql-tcp` |
| `monitor_name` | Yes | Human-readable name | `PostgreSQL Port Check` |
| `schedule` | No | Check frequency | `@every 30s` (default) |
| `hosts` | Yes | Array of host:port | `["localhost:5432"]` |
| `check_send` | No | Data to send | `PING` |
| `check_receive` | No | Expected response | `PONG` |
| `ssl_enabled` | No | Enable SSL/TLS | `true`/`false` |
| `ssl_ca` | No | CA certificate path | `/etc/ssl/ca.crt` |
| `ssl_certificate` | No | Client certificate | `/etc/ssl/client.crt` |
| `ssl_key` | No | Client key | `/etc/ssl/client.key` |
| `ssl_verification_mode` | No | SSL verification mode | `certificate` (default) |
| `timeout` | No | Connection timeout | `3s` |

### ICMP Monitor (icmp.yml.erb)

| Variable | Required | Description | Example |
|----------|----------|-------------|---------|
| `monitor_id` | Yes | Unique monitor identifier | `service-ping` |
| `monitor_name` | Yes | Human-readable name | `Service Ping Check` |
| `schedule` | No | Check frequency | `@every 30s` (default) |
| `hosts` | Yes | Array of IPs/hostnames | `["10.0.1.100"]` |
| `wait` | No | Wait between requests | `1s` (default) |
| `timeout` | No | Ping timeout | `2s` |

## Notes

- All monitors are automatically reloaded every 10 seconds (configured in heartbeat.yml)
- Monitors are loaded from `/etc/heartbeat/monitors.d/*.yml`
- Each service cookbook should create its own monitor files
- Use descriptive monitor IDs to avoid conflicts
- Heartbeat service will be restarted when monitor configuration changes

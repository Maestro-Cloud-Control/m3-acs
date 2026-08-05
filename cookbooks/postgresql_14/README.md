# Name: PostgreSQL

## Short description:
### Open-source, enterprise-grade relational database known for reliability, SQL compliance, and extensibility

## Description:
### PostgreSQL is a powerful, open-source relational database management system (RDBMS) renowned for its robustness, standards compliance, and rich feature set. It offers ACID transactions, advanced indexing, full-text search, partitioning, and a sophisticated query planner for high performance at scale. With strong extensibility—including custom data types, functions, and popular extensions like PostGIS—PostgreSQL supports a wide array of use cases from OLTP workloads to analytics. Security features such as roles, row-level security, and SSL/TLS, along with replication (streaming and logical) and high availability options, make it a trusted choice for production systems. Backed by a vibrant community and permissive licensing, PostgreSQL integrates well with modern application stacks and operational tooling.

## Instructions:
While activating service you can specify following parameters:
- root_volume_size: Size of instance root volume, in GB. Example: '25' - 25 GB.
- security_groups: List of security group IDs, separated by comma. Example: 'sg-123abc,sg-456def'.
- subnet_id: Subnet ID where instance will be deployed.
- key_name: Your SSH key name. You can add it in 'Management' tab.

- m3e_postgresql_username: Username for superuser that will be created.
- m3e_postgresql_db_name: Name of created database.
- m3e_postgresql_port: Port where service will work
- configure_ssl: Configure database to work with SSL. 

If 'configure_ssl' set - will generate local CA key and certificate, server key and certificate (signed by CA, CN=<instance Private DNS>) and client key and certificate (also signed by CA). Server will require certificates to connect so you can connect using created user only with client.key, client.crt, rootCA.crt. You can find these files on "/etc/ssl/private/rds" directory. User's password also required.
If 'configure_ssl' unset - you can login with created user using user's password.

## Audit Logging with pg_audit

This cookbook includes comprehensive pg_audit configuration for PostgreSQL 14. pg_audit provides detailed session and/or object audit logging via the standard PostgreSQL logging facility.

### Features

- **Session Audit Logging**: Log all statements executed by a user or for specific database objects
- **Object Audit Logging**: Log access to specific tables, views, or other database objects
- **File-based Audit Logs**: Separate audit logs using pgauditlogtofile extension
- **Granular Control**: Configure what types of statements are logged (READ, WRITE, FUNCTION, ROLE, DDL, MISC, etc.)

### Configuration Attributes

The following attributes can be configured under `node['postgresql']['pgaudit']`:

#### Core pg_audit Settings

- **enabled**: Enable/disable pg_audit (default: `true`)
- **log**: Comma-separated list of audit event types to log (default: `'write, ddl, role'`)
  - Options: `READ`, `WRITE`, `FUNCTION`, `ROLE`, `DDL`, `MISC`, `MISC_SET`, `ALL`
- **log_catalog**: Log statements in system catalog (default: `'on'`)
- **log_client**: Include audit logs in client output (default: `'off'`)
- **log_level**: PostgreSQL log level for audit entries (default: `'log'`)
  - Options: `debug5`, `debug4`, `debug3`, `debug2`, `debug1`, `info`, `notice`, `warning`, `log`
- **log_parameter**: Include parameter values in audit logs (default: `'off'`)
- **log_relation**: Include relation name in object audit logs (default: `'off'`)
- **log_statement_once**: Log statement/substatement once per execution (default: `'off'`)
- **role**: Audit logging role (default: empty)

#### pgauditlogtofile Settings

- **log_directory**: Directory for audit log files (default: `'/var/log/postgresql/audit'`)
- **log_filename**: Pattern for audit log filenames (default: `'audit-%Y-%m-%d_%H%M%S.log'`)
- **log_rotation_age**: Age after which log files are rotated (default: `'1d'`)
- **log_rotation_size**: Size at which log files are rotated (default: `'100MB'`)
- **log_truncate_on_rotation**: Truncate log file on rotation (default: `'off'`)

### Example Usage

To customize pg_audit settings, add the following to your role or environment:

```ruby
default['postgresql']['pgaudit']['enabled'] = true
default['postgresql']['pgaudit']['log'] = 'all'  # Log all statement types
default['postgresql']['pgaudit']['log_catalog'] = 'on'
default['postgresql']['pgaudit']['log_parameter'] = 'on'  # Include parameters
default['postgresql']['pgaudit']['log_directory'] = '/var/log/postgresql/audit'
default['postgresql']['pgaudit']['log_rotation_size'] = '500MB'
```

### Audit Log Classes

- **READ**: SELECT, COPY
- **WRITE**: INSERT, UPDATE, DELETE, TRUNCATE, COPY
- **FUNCTION**: Function calls and DO blocks
- **ROLE**: GRANT, REVOKE, CREATE/ALTER/DROP ROLE
- **DDL**: All DDL not included in ROLE class
- **MISC**: DISCARD, FETCH, CHECKPOINT, VACUUM, etc.
- **MISC_SET**: SET, ALTER SYSTEM
- **ALL**: All of the above

### Viewing Audit Logs

Audit logs are written to:
- Main PostgreSQL log: `/var/log/postgresql/postgresql-YYYY-MM-DD.log`
- Dedicated audit log: `/var/log/postgresql/audit/audit-YYYY-MM-DD_HHMMSS.log`

Example log entry:
```
AUDIT: SESSION,1,1,WRITE,INSERT,,,"INSERT INTO users (name, email) VALUES ('John', 'john@example.com');",<not logged>
```

## Audit Logging with pg_audit

This cookbook includes comprehensive pg_audit configuration for PostgreSQL 14. pg_audit provides detailed session and/or object audit logging via the standard PostgreSQL logging facility.

### Features

- **Session Audit Logging**: Log all statements executed by a user or for specific database objects
- **Object Audit Logging**: Log access to specific tables, views, or other database objects
- **File-based Audit Logs**: Separate audit logs using pgauditlogtofile extension
- **Granular Control**: Configure what types of statements are logged (READ, WRITE, FUNCTION, ROLE, DDL, MISC, etc.)

### Configuration Attributes

The following attributes can be configured under `node['postgresql']['pgaudit']`:

#### Core pg_audit Settings

- **enabled**: Enable/disable pg_audit (default: `true`)
- **log**: Comma-separated list of audit event types to log (default: `'write, ddl, role'`)
  - Options: `READ`, `WRITE`, `FUNCTION`, `ROLE`, `DDL`, `MISC`, `MISC_SET`, `ALL`
- **log_catalog**: Log statements in system catalog (default: `'on'`)
- **log_client**: Include audit logs in client output (default: `'off'`)
- **log_level**: PostgreSQL log level for audit entries (default: `'log'`)
  - Options: `debug5`, `debug4`, `debug3`, `debug2`, `debug1`, `info`, `notice`, `warning`, `log`
- **log_parameter**: Include parameter values in audit logs (default: `'off'`)
- **log_relation**: Include relation name in object audit logs (default: `'off'`)
- **log_statement_once**: Log statement/substatement once per execution (default: `'off'`)
- **role**: Audit logging role (default: empty)

#### pgauditlogtofile Settings

- **log_directory**: Directory for audit log files (default: `'/var/log/postgresql/audit'`)
- **log_filename**: Pattern for audit log filenames (default: `'audit-%Y-%m-%d_%H%M%S.log'`)
- **log_rotation_age**: Age after which log files are rotated (default: `'1d'`)
- **log_rotation_size**: Size at which log files are rotated (default: `'100MB'`)
- **log_truncate_on_rotation**: Truncate log file on rotation (default: `'off'`)

### Example Usage

To customize pg_audit settings, add the following to your role or environment:

```ruby
default['postgresql']['pgaudit']['enabled'] = true
default['postgresql']['pgaudit']['log'] = 'all'  # Log all statement types
default['postgresql']['pgaudit']['log_catalog'] = 'on'
default['postgresql']['pgaudit']['log_parameter'] = 'on'  # Include parameters
default['postgresql']['pgaudit']['log_directory'] = '/var/log/postgresql/audit'
default['postgresql']['pgaudit']['log_rotation_size'] = '500MB'
```

### Audit Log Classes

- **READ**: SELECT, COPY
- **WRITE**: INSERT, UPDATE, DELETE, TRUNCATE, COPY
- **FUNCTION**: Function calls and DO blocks
- **ROLE**: GRANT, REVOKE, CREATE/ALTER/DROP ROLE
- **DDL**: All DDL not included in ROLE class
- **MISC**: DISCARD, FETCH, CHECKPOINT, VACUUM, etc.
- **MISC_SET**: SET, ALTER SYSTEM
- **ALL**: All of the above

### Viewing Audit Logs

Audit logs are written to:
- Main PostgreSQL log: `/var/log/postgresql/postgresql-YYYY-MM-DD.log`
- Dedicated audit log: `/var/log/postgresql/audit/audit-YYYY-MM-DD_HHMMSS.log`

Example log entry:
```
AUDIT: SESSION,1,1,WRITE,INSERT,,,"INSERT INTO users (name, email) VALUES ('John', 'john@example.com');",<not logged>
```

## Audit Logging with pg_audit

This cookbook includes comprehensive pg_audit configuration for PostgreSQL 14. pg_audit provides detailed session and/or object audit logging via the standard PostgreSQL logging facility.

### Features

- **Session Audit Logging**: Log all statements executed by a user or for specific database objects
- **Object Audit Logging**: Log access to specific tables, views, or other database objects
- **File-based Audit Logs**: Separate audit logs using pgauditlogtofile extension
- **Granular Control**: Configure what types of statements are logged (READ, WRITE, FUNCTION, ROLE, DDL, MISC, etc.)

### Configuration Attributes

The following attributes can be configured under `node['postgresql']['pgaudit']`:

#### Core pg_audit Settings

- **enabled**: Enable/disable pg_audit (default: `true`)
- **log**: Comma-separated list of audit event types to log (default: `'write, ddl, role'`)
  - Options: `READ`, `WRITE`, `FUNCTION`, `ROLE`, `DDL`, `MISC`, `MISC_SET`, `ALL`
- **log_catalog**: Log statements in system catalog (default: `'on'`)
- **log_client**: Include audit logs in client output (default: `'off'`)
- **log_level**: PostgreSQL log level for audit entries (default: `'log'`)
  - Options: `debug5`, `debug4`, `debug3`, `debug2`, `debug1`, `info`, `notice`, `warning`, `log`
- **log_parameter**: Include parameter values in audit logs (default: `'off'`)
- **log_relation**: Include relation name in object audit logs (default: `'off'`)
- **log_statement_once**: Log statement/substatement once per execution (default: `'off'`)
- **role**: Audit logging role (default: empty)

#### pgauditlogtofile Settings

- **log_directory**: Directory for audit log files (default: `'/var/log/postgresql/audit'`)
- **log_filename**: Pattern for audit log filenames (default: `'audit-%Y-%m-%d_%H%M%S.log'`)
- **log_rotation_age**: Age after which log files are rotated (default: `'1d'`)
- **log_rotation_size**: Size at which log files are rotated (default: `'100MB'`)
- **log_truncate_on_rotation**: Truncate log file on rotation (default: `'off'`)

### Example Usage

To customize pg_audit settings, add the following to your role or environment:

```ruby
default['postgresql']['pgaudit']['enabled'] = true
default['postgresql']['pgaudit']['log'] = 'all'  # Log all statement types
default['postgresql']['pgaudit']['log_catalog'] = 'on'
default['postgresql']['pgaudit']['log_parameter'] = 'on'  # Include parameters
default['postgresql']['pgaudit']['log_directory'] = '/var/log/postgresql/audit'
default['postgresql']['pgaudit']['log_rotation_size'] = '500MB'
```

### Audit Log Classes

- **READ**: SELECT, COPY
- **WRITE**: INSERT, UPDATE, DELETE, TRUNCATE, COPY
- **FUNCTION**: Function calls and DO blocks
- **ROLE**: GRANT, REVOKE, CREATE/ALTER/DROP ROLE
- **DDL**: All DDL not included in ROLE class
- **MISC**: DISCARD, FETCH, CHECKPOINT, VACUUM, etc.
- **MISC_SET**: SET, ALTER SYSTEM
- **ALL**: All of the above

### Viewing Audit Logs

Audit logs are written to:
- Main PostgreSQL log: `/var/log/postgresql/postgresql-YYYY-MM-DD.log`
- Dedicated audit log: `/var/log/postgresql/audit/audit-YYYY-MM-DD_HHMMSS.log`

Example log entry:
```
AUDIT: SESSION,1,1,WRITE,INSERT,,,"INSERT INTO users (name, email) VALUES ('John', 'john@example.com');",<not logged>
```

## Audit Logging with pg_audit

This cookbook includes comprehensive pg_audit configuration for PostgreSQL 14. pg_audit provides detailed session and/or object audit logging via the standard PostgreSQL logging facility.

### Features

- **Session Audit Logging**: Log all statements executed by a user or for specific database objects
- **Object Audit Logging**: Log access to specific tables, views, or other database objects
- **File-based Audit Logs**: Separate audit logs using pgauditlogtofile extension
- **Granular Control**: Configure what types of statements are logged (READ, WRITE, FUNCTION, ROLE, DDL, MISC, etc.)

### Configuration Attributes

The following attributes can be configured under `node['postgresql']['pgaudit']`:

#### Core pg_audit Settings

- **enabled**: Enable/disable pg_audit (default: `true`)
- **log**: Comma-separated list of audit event types to log (default: `'write, ddl, role'`)
  - Options: `READ`, `WRITE`, `FUNCTION`, `ROLE`, `DDL`, `MISC`, `MISC_SET`, `ALL`
- **log_catalog**: Log statements in system catalog (default: `'on'`)
- **log_client**: Include audit logs in client output (default: `'off'`)
- **log_level**: PostgreSQL log level for audit entries (default: `'log'`)
  - Options: `debug5`, `debug4`, `debug3`, `debug2`, `debug1`, `info`, `notice`, `warning`, `log`
- **log_parameter**: Include parameter values in audit logs (default: `'off'`)
- **log_relation**: Include relation name in object audit logs (default: `'off'`)
- **log_statement_once**: Log statement/substatement once per execution (default: `'off'`)
- **role**: Audit logging role (default: empty)

#### pgauditlogtofile Settings

- **log_directory**: Directory for audit log files (default: `'/var/log/postgresql/audit'`)
- **log_filename**: Pattern for audit log filenames (default: `'audit-%Y-%m-%d_%H%M%S.log'`)
- **log_rotation_age**: Age after which log files are rotated (default: `'1d'`)
- **log_rotation_size**: Size at which log files are rotated (default: `'100MB'`)
- **log_truncate_on_rotation**: Truncate log file on rotation (default: `'off'`)

### Example Usage

To customize pg_audit settings, add the following to your role or environment:

```ruby
default['postgresql']['pgaudit']['enabled'] = true
default['postgresql']['pgaudit']['log'] = 'all'  # Log all statement types
default['postgresql']['pgaudit']['log_catalog'] = 'on'
default['postgresql']['pgaudit']['log_parameter'] = 'on'  # Include parameters
default['postgresql']['pgaudit']['log_directory'] = '/var/log/postgresql/audit'
default['postgresql']['pgaudit']['log_rotation_size'] = '500MB'
```

### Audit Log Classes

- **READ**: SELECT, COPY
- **WRITE**: INSERT, UPDATE, DELETE, TRUNCATE, COPY
- **FUNCTION**: Function calls and DO blocks
- **ROLE**: GRANT, REVOKE, CREATE/ALTER/DROP ROLE
- **DDL**: All DDL not included in ROLE class
- **MISC**: DISCARD, FETCH, CHECKPOINT, VACUUM, etc.
- **MISC_SET**: SET, ALTER SYSTEM
- **ALL**: All of the above

### Viewing Audit Logs

Audit logs are written to:
- Main PostgreSQL log: `/var/log/postgresql/postgresql-YYYY-MM-DD.log`
- Dedicated audit log: `/var/log/postgresql/audit/audit-YYYY-MM-DD_HHMMSS.log`

Example log entry:
```
AUDIT: SESSION,1,1,WRITE,INSERT,,,"INSERT INTO users (name, email) VALUES ('John', 'john@example.com');",<not logged>
```

## Audit Logging with pg_audit

This cookbook includes comprehensive pg_audit configuration for PostgreSQL 14. pg_audit provides detailed session and/or object audit logging via the standard PostgreSQL logging facility.

### Features

- **Session Audit Logging**: Log all statements executed by a user or for specific database objects
- **Object Audit Logging**: Log access to specific tables, views, or other database objects
- **File-based Audit Logs**: Separate audit logs using pgauditlogtofile extension
- **Granular Control**: Configure what types of statements are logged (READ, WRITE, FUNCTION, ROLE, DDL, MISC, etc.)

### Configuration Attributes

The following attributes can be configured under `node['postgresql']['pgaudit']`:

#### Core pg_audit Settings

- **enabled**: Enable/disable pg_audit (default: `true`)
- **log**: Comma-separated list of audit event types to log (default: `'write, ddl, role'`)
  - Options: `READ`, `WRITE`, `FUNCTION`, `ROLE`, `DDL`, `MISC`, `MISC_SET`, `ALL`
- **log_catalog**: Log statements in system catalog (default: `'on'`)
- **log_client**: Include audit logs in client output (default: `'off'`)
- **log_level**: PostgreSQL log level for audit entries (default: `'log'`)
  - Options: `debug5`, `debug4`, `debug3`, `debug2`, `debug1`, `info`, `notice`, `warning`, `log`
- **log_parameter**: Include parameter values in audit logs (default: `'off'`)
- **log_relation**: Include relation name in object audit logs (default: `'off'`)
- **log_statement_once**: Log statement/substatement once per execution (default: `'off'`)
- **role**: Audit logging role (default: empty)

#### pgauditlogtofile Settings

- **log_directory**: Directory for audit log files (default: `'/var/log/postgresql/audit'`)
- **log_filename**: Pattern for audit log filenames (default: `'audit-%Y-%m-%d_%H%M%S.log'`)
- **log_rotation_age**: Age after which log files are rotated (default: `'1d'`)
- **log_rotation_size**: Size at which log files are rotated (default: `'100MB'`)
- **log_truncate_on_rotation**: Truncate log file on rotation (default: `'off'`)

### Example Usage

To customize pg_audit settings, add the following to your role or environment:

```ruby
default['postgresql']['pgaudit']['enabled'] = true
default['postgresql']['pgaudit']['log'] = 'all'  # Log all statement types
default['postgresql']['pgaudit']['log_catalog'] = 'on'
default['postgresql']['pgaudit']['log_parameter'] = 'on'  # Include parameters
default['postgresql']['pgaudit']['log_directory'] = '/var/log/postgresql/audit'
default['postgresql']['pgaudit']['log_rotation_size'] = '500MB'
```

### Audit Log Classes

- **READ**: SELECT, COPY
- **WRITE**: INSERT, UPDATE, DELETE, TRUNCATE, COPY
- **FUNCTION**: Function calls and DO blocks
- **ROLE**: GRANT, REVOKE, CREATE/ALTER/DROP ROLE
- **DDL**: All DDL not included in ROLE class
- **MISC**: DISCARD, FETCH, CHECKPOINT, VACUUM, etc.
- **MISC_SET**: SET, ALTER SYSTEM
- **ALL**: All of the above

### Viewing Audit Logs

Audit logs are written to:
- Main PostgreSQL log: `/var/log/postgresql/postgresql-YYYY-MM-DD.log`
- Dedicated audit log: `/var/log/postgresql/audit/audit-YYYY-MM-DD_HHMMSS.log`

Example log entry:
```
AUDIT: SESSION,1,1,WRITE,INSERT,,,"INSERT INTO users (name, email) VALUES ('John', 'john@example.com');",<not logged>
```
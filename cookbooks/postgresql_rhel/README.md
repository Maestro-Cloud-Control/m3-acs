# Name: PostgreSQL RHEL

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
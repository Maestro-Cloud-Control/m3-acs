# Name: PostgreSQL Cluster with Patroni HA

## Short description:
### Open-source, enterprise-grade relational database known for reliability, SQL compliance, and extensibility

## Description:
### PostgreSQL is a powerful, open-source relational database management system (RDBMS) renowned for its robustness, standards compliance, and rich feature set. It offers ACID transactions, advanced indexing, full-text search, partitioning, and a sophisticated query planner for high performance at scale. With strong extensibility—including custom data types, functions, and popular extensions like PostGIS—PostgreSQL supports a wide array of use cases from OLTP workloads to analytics. Security features such as roles, row-level security, and SSL/TLS, along with replication (streaming and logical) and high availability options, make it a trusted choice for production systems. Backed by a vibrant community and permissive licensing, PostgreSQL integrates well with modern application stacks and operational tooling.

## Instructions:
To connect to PostgreSQL without SSL authentication, connect directly to `postgresql.<domain>` using standard PostgreSQL connection methods:

1. Use your PostgreSQL client with the cluster endpoint `postgresql.<domain>`
2. Provide your database credentials (username and password)
3. Specify the database name you want to connect to

No additional certificate configuration is required for non-SSL connections.


To connect to PostgreSQL with SSL authentication, retrieve the client certificate from the etcd node:

1. Copy the SSL client certificate files from `/etc/etcd/ssl/client` directory on the etcd node
2. Use these certificates to establish secure connections to `postgresql.<domain>`

The client certificate files are required for SSL authentication when connecting to the PostgreSQL cluster.

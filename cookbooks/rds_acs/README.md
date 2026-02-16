# Name: PostgreSQL

## Short description:
### Open-source, enterprise-grade relational database known for reliability, SQL compliance, and extensibility.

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





## PostgreSQL: The World's Most Advanced Open Source Relational Database
*PostgreSQL is a powerful, open source object-relational database system with over 35 years of active development that has earned it a strong reputation for reliability, feature robustness, and performance. There is a wealth of information to be found describing how to install and use PostgreSQL through the official documentation. The open source community provides many helpful places to become familiar with PostgreSQL, discover how it works, and find career opportunities. Learn more on how to engage with the community.*

## MariaDB is an open source relational database management system (DBMS) that is a compatible drop-in replacement for the widely used MySQL database technology.
*MariaDB is an open source relational database management system (DBMS) that is a compatible drop-in replacement for the widely used MySQL database technology. It was created as a software fork of MySQL by developers who played key roles in building the original database; they devised MariaDB in 2009 in response to Oracle Corp.'s acquisition of MySQL.

MariaDB is based on SQL and supports ACID-style data processing with guaranteed atomicity, consistency, isolation and durability for transactions. Among other features, the database also supports JSON APIs, parallel data replication and multiple storage engines, including InnoDB, MyRocks, Spider, Aria, TokuDB, Cassandra and MariaDB ColumnStore.*
```bash
# testing from localhost; command line used
mysql -u root -p
mysql -u USER_NAME -p DB_NAME

SHOW DATABASES;
```

## MySQL is a relational database management system
*A relational database stores data in separate tables rather than putting all the data in one big storeroom. The database structure is organized into physical files optimized for speed.*

```bash
# testing from localhost; command line used
mysql -u root -p

# mysql -u USER_NAME -p DB_NAME
mysql -u admin -p 
mysql -u admin -p admin_db

# SQL
SHOW DATABASES;
```

## sqlite 
*SQLite, a lightweight and versatile open-source database engine. Unleash the power of SQLite’s features for seamless data storage and management on your system today!*

*Features of SQLite
Here are some of the commendable features of SQLite:
- Serverless and Self-Contained: No configuration is needed; it’s easy to use.
- Zero Setup Hassle: Perfect for quick deployment and simple applications.
- Cross-Platform Compatibility: Works on Ubuntu 22.04, Windows, macOS, and more.
- Small Memory Footprint: Ideal for resource-constrained environments.
- Full ACID Transaction Support: Ensures data integrity and reliability.
- Single Database File: Easy management and transfer in one file.
- No Separate Database Server: Simplifies deployment and reduces overhead.
- High Performance: Optimized for efficient data access and query execution.
- Wide Language Support: Compatible with multiple programming languages.
- Open-Source and Free: Affordable option for developers and businesses.
*

```bash
# to Access SQLite on Ubuntu 22.04
# sqlite is running in the background. You can access it by using the given command and then press Enter:

sqlite3
```



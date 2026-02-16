# Name: PostgreSQL Cluster

## Short description:
### High-availability PostgreSQL cluster with master-replica streaming replication for production workloads

## Description:
### PostgreSQL Cluster provides a robust, production-ready PostgreSQL 14 deployment configured in a high-availability cluster with one master and two replica nodes using streaming replication. The cluster features automatic SSL/TLS encryption, performance tuning, and seamless failover capabilities. It includes comprehensive certificate management with self-signed CA for secure communications between nodes and clients. The setup supports both domain-based and IP-based configurations, making it suitable for various deployment scenarios from development to enterprise production environments.
# Supported OS images:
```
Ubuntu22.04_64-bit
RHEL8_64-bit
RHEL9_64-bit
```



## Instructions:
### After the PaaS service is created, you can connect to PostgreSQL using the master node's public IPv4 address or public DNS name. Use the admin credentials (username and password) that were sent to your email during service setup. The service automatically creates both admin and application users with their respective databases.

### SSL Configuration:
If SSL is enabled during setup, you'll need the SSL certificates for secure connections:

1. **Certificate Location**: `/etc/ssl/postgresql/` on any cluster node
2. **Required Files**:
   - `CAs/public.crt` - Root CA certificate
   - `client/public.crt` - Client certificate
   - `client/private.key` - Client private key

When deploying through the setup wizard, you can configure:

- **key_name**: SSH key for instance access
- **root_volume_size**: Size of instance root volume in GB (default: 8)
- **security_groups**: Comma-separated list of security group IDs
- **subnet_id**: Subnet ID for instance deployment
- **configure_ssl**: Enable SSL/TLS (default: true)
- **domain**: Domain for certificate generation (default: service.example.com)
- **m3e_admin_user_name**: PostgreSQL admin username (default: admin)
- **m3ahe_admin_user_password**: PostgreSQL admin user password (sent to email)
- **m3e_user_name**: Application user name (default: user)
- **m3ahe_user_password**: Application user password (sent to email)
- **m3e_database_name**: Application database name (default: userdb)
- **m3e_service_port**: PostgreSQL port (default: 5432)

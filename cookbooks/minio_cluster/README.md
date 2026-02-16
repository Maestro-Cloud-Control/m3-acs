# Name: MinIO Cluster

## Short description:
### High-performance, open-source object storage cluster for scalable and cloud-native applications

## Description:
### MinIO provides an S3-compatible API for object storage, enabling seamless integration with other services and tools. It is optimized for high-speed operations, making it suitable for environments that demand fast data access and throughput. With features such as distributed mode, data replication, and security integrations, MinIO caters to modern storage needs and scales efficiently across on-premise and cloud infrastructures. By leveraging a lightweight design, MinIO ensures smooth deployment and simple management for developers and system administrators alike.
```
Ubuntu22.04_64-bit
RHEL8_64-bit
RHEL9_64-bit
```

## Instructions:
### 
After the PaaS service is created, you can use the public IPv4 address or public DNS name provided by the PaaS to log in to the MinIO UI. Use the user and the password that was sent to your email during the service setup. 
Use WebUI port specified in wizard to connect to Web Console, and API port to have programmatical access (mc, other S3 clients...)
If you choose `configure ssl` option - MinIO will be configured to use self-signed certificates (automatically ngenerated). To connect with `mc` you need to copy file `/etc/minio/certs/CAs/public.crt` to `~/.mc/certs/CAs` directory to allow MinIO Client resolve certificates properly. After that you can set alias to node with command `mc alias set <alias-name> https://<node-fqdn>:9000 <username> <password>` to work with cluster. If you provided domain in setup wizard, self-generated CA will resolve this domains: <domain>, <private dns>.

While starting service, in setup wizard following parameters are available:
- key_name: Your SSH key name. You can add it in 'Management' tab.
- root_volume_size: Size of instance root volume, in GB. Example: '25' - 25 GB.
- subnet_id: Subnet ID where instance will be deployed.
- security_groups: List of security group IDs, separated by comma. Example: 'sg-123abc,sg-456def'.

- m3e_minio_user_name: Username for superuser that will be created.
- m3e_api_port: The port on which the server will listen for API connections.
- m3e_console_port: The port on which the WebUI server will listen for connections.

- configure_ssl: Option to configure server work in SSL mode (SSL certificates will be auto-generated). Requires domain specification in field below.
- domain: Domain that will be included to CN of self-signed certificates.

- configure_kes: Option to setup MinIO key exchange service (KES). Requires Vault endpoint and AppRole credentials specification in fields below.
- m3e_vault_endpoint: Vault endpoint for KES integration.
- m3e_vault_kv_name: Vault secrets engine name for KES integration. 
- m3e_vault_kv_path: Vault secrets path for KES integration. 
- m3e_vault_auth_role_id: Vault AppRole RoleID for KES integration.
- m3e_vault_auth_secret_id: Vault AppRole SecretID for KES integration. 

- enable_backup: Enables backup feature, registers this instance to backup server.
- backup_server: Backup server name 

For KES integration, Vault should have kv version 2 secret engine created, also AppRole role should have poicy attached with following permissions:
```
path "<m3e_vault_kv_name>/data/<m3e_vault_kv_path>/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}
path "<m3e_vault_kv_name>/metadata/<m3e_vault_kv_path>/*" {
  capabilities = ["list", "read", "delete"]
}
```
Example:
```
path "kv/data/minio/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}
path "kv/metadata/minio/*" {
  capabilities = ["list", "read", "delete"]
}
```

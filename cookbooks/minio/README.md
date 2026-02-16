# Name: MinIO

## Short description:
### High-performance, open-source object storage for scalable and cloud-native applications

## Description:
### MinIO provides an S3-compatible API for object storage, enabling seamless integration with other services and tools. It is optimized for high-speed operations, making it suitable for environments that demand fast data access and throughput. With features such as distributed mode, data replication, and security integrations, MinIO caters to modern storage needs and scales efficiently across on-premise and cloud infrastructures. By leveraging a lightweight design, MinIO ensures smooth deployment and simple management for developers and system administrators alike.

## Instructions:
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

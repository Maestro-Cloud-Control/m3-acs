# Name: OpenBao

## Short description:
### Open-source secrets management and cryptographic services platform compatible with HashiCorp Vault

## Description:
### OpenBao is a powerful, open-source secrets management and encryption platform designed to securely store, manage, and control access to sensitive data such as passwords, API keys, certificates, and encryption keys. Built as a fully open and community-driven alternative to HashiCorp Vault, OpenBao maintains protocol and API compatibility while providing transparent governance and long-term open licensing. It provides secure secret storage with fine-grained access control, dynamic secrets for databases and cloud providers, and cryptographic services such as encryption-as-a-service, signing, and key management. OpenBao supports multiple storage backends including file, Raft, and cloud backends, enabling both single-node and highly available cluster deployments.

## Instructions:
While activating service you can specify following parameters:
- root_volume_size: Size of instance root volume, in GB. Example: '25' - 25 GB.
- security_groups: List of security group IDs, separated by comma. Example: 'sg-123abc,sg-456def'.
- subnet_id: Subnet ID where instance will be deployed.
- key_name: Your SSH key name. You can add it in 'Management' tab.

- m3e_openbao_username: Username for superuser that will be created.
- m3e_openbao_port: Port where service will work
- configure_ssl: Configure database to work with SSL. 

If 'configure_ssl' set - will generate local CA key and certificate, server key and certificate (signed by CA, CN=<instance Private DNS>) and client key and certificate (also signed by CA). Server will require certificates to connect so you can connect using created user only with client.key, client.crt, rootCA.crt. You can find these files on "/etc/ssl/private/rds" directory. User's password also required.
If 'configure_ssl' unset - you can login with created user using user's password.
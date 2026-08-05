# Name: OpenBao Cluster

## Short description:
### Highly available secret management tool for storing, securely accessing, and tightly controlling sensitive data

## Description:
### OpenBao is a tool designed to securely store and access secrets such as API keys, passwords, certificates, and encryption keys. It provides fine-grained access control, key rotation, and encryption-as-a-service capabilities, making it ideal for environments prioritizing security and compliance. OpenBao integrates seamlessly with various applications, cloud providers, and identity platforms, enabling smooth secret management workflows. With features like dynamic secrets, auditing, and secret revocation, OpenBao ensures sensitive data is protected throughout its lifecycle.

# Instructions:
After creating the PaaS OpenBao service, use the provided public IPv4 address or public DNS name to access the OpenBao server and port specified in setup wizard to connect to OpenBao. If you select `initialize_openBao` in setup wizard - OpenBao will be:
- automatically initialized,
- unseal keys and root token stored in `/apps/OpenBao/keys` file,
- unsealed and specified user created with specified password.
If you select `enable_autounseal` - service `OpenBao-unseal` will be created. It will unseal OpenBao using keys stored in `/apps/openbao/keys` file each time as you restart OpenBao service (or instance).
If you select `configure_ssl` - self-signed certificates will be generated and OpenBao will use them. To connect to OpenBao via CLI you have to use generated CA certificate. You can get it from `/etc/openbao/certs/rootCA.crt` path. Domain specified in setup wizard will be used in SAN for self-signed certificate generation.

# Additional Notes:
- If you plan to deploy dynamic secrets or encryption-as-a-service, enable the respective secrets engines (e.g., `kv`, `database`, or `transit`).

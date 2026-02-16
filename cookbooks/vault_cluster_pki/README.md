# Name: Vault Cluster PKI

## Short description:
### Highly available secret management tool for storing, securely accessing, and tightly controlling sensitive data

## Description:
### Vault is a tool designed to securely store and access secrets such as API keys, passwords, certificates, and encryption keys. It provides fine-grained access control, key rotation, and encryption-as-a-service capabilities, making it ideal for environments prioritizing security and compliance. Vault integrates seamlessly with various applications, cloud providers, and identity platforms, enabling smooth secret management workflows. With features like dynamic secrets, auditing, and secret revocation, Vault ensures sensitive data is protected throughout its lifecycle.
# Supported OS images:
```
Ubuntu22.04_64-bit
RHEL8_64-bit
RHEL9_64-bit
```

# Instructions:
After creating the PaaS Vault service, use the provided public IPv4 address or public DNS name to access the Vault server and port specified in setup wizard to connect to Vault. If you select `initialize_vault` in setup wizard - Vault will be:
- automatically initialized,
- unseal keys and root token stored in `/apps/vault/keys` file,
- unsealed and specified user created with specified password.
If you select `enable_autounseal` - service `vault-unseal` will be created. It will unseal vault using keys stored in `/apps/vault/keys` file each time as you restart Vault service (or instance).
If you select `configure_ssl` - self-signed certificates will be generated and Vault will use them. To connect to Vault via CLI you have to use generated CA certificate. You can get it from `/etc/vault/certs/rootCA.crt` path. Domain specified in setup wizard will be used in SAN for self-signed certificate generation.

# Additional Notes:
- If you plan to deploy dynamic secrets or encryption-as-a-service, enable the respective secrets engines (e.g., `kv`, `database`, or `transit`).

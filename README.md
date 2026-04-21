## Purpose

Repo for Auto Configuration Service based on CINC Infra Server v15 and CINC Infra Client v18.

## Deployment Guide

### Deploy CINC Server

Install CINC Server

> Run all commands below as a sudoer (e.g. `ubuntu`).

```bash
# Install CINC Server
curl -L https://omnitruck.cinc.sh/install.sh | sudo bash -s -- -P cinc-server -v 15

# Initial reconfigure
sudo cinc-server-ctl reconfigure
```

### Configure CINC Server

Write the server configuration, apply it, then create the organisation and users.

The server can be configured in two ways — with or without SSL.

#### Option A: With SSL

Requires a valid certificate already present on the server (e.g. obtained via Certbot or your own CA).

```bash

cat <<EOF | sudo tee /etc/cinc-project/cinc-server.rb
api_fqdn "your-cinc-server.example.com"
nginx['ssl_certificate'] = "/path/to/your/server.crt"
nginx['ssl_certificate_key'] = "/path/to/your/server.key"
nginx['ssl_protocols'] = "TLSv1.2"
addons['install'] = false
EOF
```

#### Option B: Without SSL

Suitable for internal/test environments. CINC Server will use its self-signed certificate.

```bash
cat <<EOF | sudo tee /etc/cinc-project/cinc-server.rb
api_fqdn "your-cinc-server.example.com"
addons['install'] = false
EOF
```

#### Apply changes

```bash
sudo cinc-server-ctl reconfigure
```

#### Configure organization and users

Create the `administrator` management account. The `administrator` OS user is the **knife management account** — it stores the org validator key, user keys, and knife configuration under `~/.cinc/`. You switch to this user when running `knife` commands against the CINC org. It is **not** the account that runs the CINC server — the server processes run under dedicated internal system accounts created automatically by the package during `reconfigure`.

```bash
# Create administrator user
sudo useradd -m -s /bin/bash administrator
sudo mkdir /home/administrator/.cinc
sudo chown administrator:administrator /home/administrator/.cinc

# Set parameters
ORG_NAME="your-org-name"
ADMIN_USER_NAME="your-admin-user-name"
ORCH_USER_NAME="your-orchestrator-user-name"

# Create organization
sudo cinc-server-ctl org-create $ORG_NAME $ORG_NAME -f /home/administrator/.cinc/validator.pem

# Create admin user (you will be prompted to enter password, or use --password '<password>' instead of -p)
sudo cinc-server-ctl user-create $ADMIN_USER_NAME --email $ADMIN_USER_NAME@example.com -p -f /home/administrator/$ADMIN_USER_NAME.pem

# Add user to organization as administrator
sudo cinc-server-ctl org-user-add $ORG_NAME $ADMIN_USER_NAME --admin 

# Repeat previous steps for orchestrator user
sudo cinc-server-ctl user-create $ORCH_USER_NAME --email $ORCH_USER_NAME@example.com -p -f /home/administrator/$ORCH_USER_NAME.pem
sudo cinc-server-ctl org-user-add $ORG_NAME $ORCH_USER_NAME --admin
```

## Managing the CINC Server

To interact with the CINC Server you need **CINC Workstation** — the open-source equivalent of Chef Workstation. It provides `knife`, `berks`, `cinc-client` and related tools.

CINC Workstation can be installed either:
- **On the same host as the CINC Server** — switch to the `administrator` user to operate it
- **On a remote machine** — any Linux/macOS/Windows machine with network access to the CINC Server

### Install CINC Workstation

```bash
curl -L https://omnitruck.cinc.sh/install.sh | sudo bash -s -- -P cinc-workstation
```

### Configure knife

> Full knife documentation: https://docs.cinc.sh/workstation/knife/

Run the interactive setup wizard and follow the prompts — it will ask for the server URL, organisation, username, and key path, then write the credentials file automatically.

```bash
knife configure
```

> If working from a remote machine, copy the user `.pem` key and `validator.pem` from the server first, then provide their local paths when prompted.

Fetch and trust the server's SSL certificate:

```bash
knife ssl fetch
```

Verify connectivity:

```bash
knife client list
```

### Upload Cookbooks

Cookbooks are managed with `berks` (Berkshelf), which resolves dependencies defined in `Berksfile` before uploading to the server.

> `berks`will upload cookbooks to the CINC Server defined in the [default] profile of the knife credentials file

Upload all cookbooks:

```bash
# Resolve dependencies and upload all cookbooks
rm -f Berksfile.lock
berks install
berks upload
```

Upload a specific cookbook only:

```bash
berks upload <cookbook-name>

# Example
berks upload postgresql_14
```

> `rm -f Berksfile.lock` forces dependency re-resolution. Omit it if you want to reuse the previously locked versions.

### Common Commands

```bash
# Upload cookbooks
rm Berksfile.lock && berks install && berks upload

# Search nodes
knife search 'role:docker_registry_node'
knife search node "role:k8s_master"

# Remove all nodes and clients
knife node delete $(knife node list | tr -d '\r') -y
knife client delete $(knife client list | tr -d '\r') -y
```
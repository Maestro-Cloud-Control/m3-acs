terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
}

provider "m3" {}
provider "random" {}

resource "random_id" "unique_id" {
  byte_length = 8
}

# ETCD Cluster
resource "m3_instance" "postgresql-etcd" {
  count = var.etcd_nodes
  image = var.os_image
  name = "${var.instance_name}-etcd${count.index + 1}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.etcd_shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_patroni_cluster"
  sub_network = element(split(",", var.subnet_id), count.index % length(split(",", var.subnet_id)))
  security_groups = split(",", var.security_groups)
  additional_data = {
    groupIdentifier = var.instance_name
    "device_name" = "/dev/sda1"
    "volume_size"  = "10"
    unique_id = random_id.unique_id.hex
    node_id = "etcd${count.index + 1}"
    hostname = "${var.etcd_hostname}${count.index + 1}"
    domain = var.domain
    configure_ssl = true
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    etcd_user_password = var.m3ah_etcd_user_password
    enable_backup = var.enable_backup
    backup_server = var.backup_server
    enable_monitoring = var.enable_monitoring
    monitoring_server = var.monitoring_server
    total_nodes = var.etcd_nodes + var.postgresql_nodes + var.haproxy_nodes
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  describe {
    public_ip  = false
    public_dns = false
  }
}

# PostgreSQL Cluster Nodes
resource "m3_instance" "postgresql-node" {
  count = var.postgresql_nodes
  image = var.os_image
  name = "${var.instance_name}-pgsql${count.index + 1}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.postgresql_shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_patroni_cluster"
  sub_network = element(split(",", var.subnet_id), count.index % length(split(",", var.subnet_id)))
  security_groups = split(",", var.security_groups)
  additional_data = {
    groupIdentifier = var.instance_name
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = var.add_data_volume
    postgresql_version = var.postgresql_version
    unique_id = random_id.unique_id.hex
    node_id = "psql${count.index + 1}"
    hostname = "${var.postgresql_hostname}${count.index + 1}"
    domain = var.domain
    configure_ssl = true
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    admin_user_name = var.m3e_admin_user_name
    admin_user_password = var.m3ahe_admin_user_password
    database_name = var.m3e_database_name
    replication_password = var.m3ah_replication_password
    etcd_user_password = var.m3ah_etcd_user_password
    enable_backup = var.enable_backup
    backup_server = var.backup_server
    enable_monitoring = var.enable_monitoring
    monitoring_server = var.monitoring_server
    total_nodes = var.etcd_nodes + var.postgresql_nodes + var.haproxy_nodes
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  describe {
    public_ip  = false
    public_dns = false
  }
  depends_on = [m3_instance.postgresql-etcd]
}

# HAProxy Cluster
resource "m3_instance" "postgresql-haproxy" {
  count = var.haproxy_nodes
  image = var.os_image
  name = "${var.instance_name}-haproxy${count.index + 1}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.haproxy_shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_patroni_cluster"
  sub_network = element(split(",", var.haproxy_subnet_id), count.index % length(split(",", var.haproxy_subnet_id)))
  security_groups = split(",", var.security_groups)
  additional_data = {
    groupIdentifier = var.instance_name
    "device_name" = "/dev/sda1"
    "volume_size"  = "10"
    unique_id = random_id.unique_id.hex
    node_id = "haproxy${count.index + 1}"
    hostname = "${var.haproxy_hostname}${count.index + 1}"
    domain = var.domain
    configure_ssl = true
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    enable_backup = var.enable_backup
    backup_server = var.backup_server 
    enable_monitoring = var.enable_monitoring
    monitoring_server = var.monitoring_server
    total_nodes = var.etcd_nodes + var.postgresql_nodes + var.haproxy_nodes
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  describe {
    public_ip  = false
    public_dns = false
  }
  depends_on = [m3_volume.wal-volume]
}

# Data volumes for PostgreSQL nodes
resource "m3_volume" "data-volume" {
  count = var.add_data_volume ? var.postgresql_nodes : 0
  instance_id = m3_instance.postgresql-node[count.index].id
  name = "${var.postgresql_hostname}${count.index + 1}-data-volume-${random_id.unique_id.hex}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  size_in_gb = var.data_volume_size
  additional_data = {
    "volume_type" = "gp3"
    "volume_iops"  = "3000"
    "volume_throughput" = "150"
    "volume_size" = var.data_volume_size
  }
}

# WAL volumes for PostgreSQL nodes
resource "m3_volume" "wal-volume" {
  count = var.add_data_volume ? var.postgresql_nodes : 0
  instance_id = m3_instance.postgresql-node[count.index].id
  name = "${var.postgresql_hostname}${count.index + 1}-wal-volume-${random_id.unique_id.hex}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  size_in_gb = var.wal_volume_size
  additional_data = {
    "volume_type" = "gp3"
    "volume_iops"  = "3000"
    "volume_throughput" = "150"
    "volume_size" = var.wal_volume_size
  }
  depends_on = [m3_volume.data-volume]
}

# General Configuration
variable "instance_name" {
  description = "Instance name prefix (deprecated, use component-specific hostnames)"
  default     = "postgresql-ha-node"
}
variable "os_image" {
  description = "Instance OS image"
  default     = "Ubuntu22.04_64-bit"
}

variable "etcd_shape" {
  description = "ETCD instance shape"
  default     = "SMALL"
}
variable "postgresql_shape" {
  description = "PostgreSQL instance shape"
  default     = "MEDIUM"
}
variable "haproxy_shape" {
  description = "HAProxy instance shape"
  default     = "SMALL"
}

variable "key_name" {
  description = "SSH key name to apply to instance"
}
variable "subnet_id" {
  description = "Comma-separated list of subnet IDs (subnet1 or subnet1,subnet2,subnet3)"
  default     = "subnet-0164d58d072170dc2"
}
variable "haproxy_subnet_id" {
  description = "Subnet ID ofr haproxy instance"
  default     = "subnet-0164d58d072170dc2"
}
variable "security_groups" {
  description = "Comma-separated list of security group IDs"
  default     = "sg-098f4950bf2e34dbe"
}
variable "root_volume_size" {
  description = "Root volume size"
  default = "10"
}
variable "add_data_volume" {
  description = "Additional data volume"
  default = true
}
variable "data_volume_size" {
  description = "Data volume size"
  default = "20"
}
variable "wal_volume_size" {
  description = "Data volume size"
  default = "20"
}
variable "postgresql_version" {
  description = "PostgreSQL engine version"
  default = "14"
}

# Nodes size configuration
variable "etcd_nodes" {
  description = "Number of ETCD nodes"
  default     = "1"
}
variable "postgresql_nodes" {
  description = "Number of PostgreSQL nodes (minimum 3)"
  default     = "3"
  type        = number
  validation {
    condition     = var.postgresql_nodes >= 3
    error_message = "Cluster size must be 3 or greater for proper PostgreSQL HA operation."
  }
}
variable "haproxy_nodes" {
  description = "Number of HAProxy nodes"
  default     = 1
}

variable "etcd_hostname" {
  description = "ETCD hostname prefix"
  default     = "etcd"
}
variable "postgresql_hostname" {
  description = "PostgreSQL hostname prefix"
  default     = "pgsql"
}
variable "haproxy_hostname" {
  description = "HAProxy hostname prefix"
  default     = "postgresql"
}
variable "domain" {
  description = "Domain that will be used to generate certificates (pgsqlN.<domain>)"
  default     = "example.com"
}
variable "use_pki_cert" {
  description = "Request certificate from Vault PKI server"
  default     = false
}
variable "vault_service_name" {
  description = "Name of Vault certification server"
  default     = "mcc-vault-server"
}

variable "m3e_admin_user_name" {
  description = "PostgreSQL admin user name"
  default     = "admin"
  type        = string
}
variable "m3ahe_admin_user_password" {
  description = "PostgreSQL admin user password"
  sensitive   = true
}
variable "m3e_database_name" {
  description = "PostgreSQL database name"
  default     = "admin_db"
  type        = string
}
variable "m3ah_replication_password" {
  description = "PostgreSQL replication user password (autogenerated)"
  sensitive   = true
}
variable "m3ah_etcd_user_password" {
  description = "PostgreSQL etcd user password"
  sensitive   = true
}

variable "enable_backup" {
  description = "Enables integration with specified Backup server"
  default     = false
}
variable "backup_server" {
  description = "Name of Bareos server where new instance will be registered"
  default     = "mcc-backup-server"
}
variable "enable_monitoring" {
  description = "Enables integration with specified Backup server"
  default     = false
}
variable "monitoring_server" {
  description = "Name of Bareos server where new instance will be registered"
  default     = "mcc-monitoring-service"
}
variable "enable_audit" {
  description = "Enables audit logs collection"
  default     = false
}

variable "m3_regionName" {
  description = "Region name"
  type        = string
}
variable "m3_tenantName" {
  description = "Tenant name"
  type        = string
}
variable "m3_owner" {
  description = "Owner"
  type        = string
}
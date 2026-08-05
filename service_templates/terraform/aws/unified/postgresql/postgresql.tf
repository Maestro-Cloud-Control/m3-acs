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

# PostgreSQL Instance
resource "m3_instance" "postgresql-instance" {
  image = var.OS_image
  name = var.instance_name
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql"
  sub_network = split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = var.add_data_volume
    postgresql_version = var.postgresql_version
    unique_id = random_id.unique_id.hex
    hostname = var.hostname
    domain = var.domain
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    admin_user_name = var.m3e_admin_user_name
    admin_user_password = var.m3ahe_admin_user_password
    db_name = var.m3e_db_name
    port = var.m3e_service_port
    enable_backup = var.enable_backup
    backup_server = var.backup_server
    enable_monitoring = var.enable_monitoring
    monitoring_server = var.monitoring_server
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

resource "m3_volume" "data-volume" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.postgresql-instance.id
  name = "${var.instance_name}-data-volume-${random_id.unique_id.hex}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  size_in_gb = var.data_volume_size
  additional_data = {
    "volume_type" = "gp3"
    "volume_iops"  = "3000"
    "volume_throughput" = "150"
    "volume_size" = var.data_volume_size
  }
  
  depends_on = [m3_instance.postgresql-instance]
}

resource "m3_volume" "wal-volume" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.postgresql-instance.id
  name = "${var.instance_name}-wal-volume-${random_id.unique_id.hex}"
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

# Variables

variable "instance_name" {
  description = "Instance name prefix"
  default     = "postgresql-instance"
}
variable "OS_image" {
  description = "Instance OS image"
  default     = "Ubuntu22.04_64-bit"
}
variable "shape" {
  description = "Instance shape"
  default     = "XL2"
}
variable "key_name" {
  description = "SSH key name to apply to instance"
}
variable "subnet_id" {
  description = "Comma-separated list of subnet IDs (subnet1 or subnet1,subnet2,subnet3)"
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
  description = "Version of PostgreSQL server"
  default = "14"  
}

variable "hostname" {
  description = "Hostname of instance"
  default     = "postgresql"
}
variable "domain" {
  description = "Domain that will be used to generate certificates (kafkaN.<domain>)"
  default     = "service.example.com"
}
variable "configure_ssl" {
  description = "Enable SSL/TLS configuration for PostgreSQL"
  default     = true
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
variable "m3e_db_name" {
  description = "PostgreSQL database name"
  default     = "admin_db"
  type        = string
}
variable "m3e_service_port" {
  description = "Port for PostgreSQL service"
  default     = "5432"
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
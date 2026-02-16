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

resource "m3_instance" "mongodb_instance" {
  count = var.cluster_size
  image = var.OS_image
  name = "${var.instance_name}${format("%02d", count.index + 1)}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "mongodb_cluster"
  additional_data = {
    node_id = tostring(count.index + 1)
    cluster_size = var.cluster_size
    unique_id = random_id.unique_id.hex
    add_data_volume = var.add_data_volume
    hostname = "${var.hostname}${count.index + 1}"
    domain = "azin.local"
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    admin_name = var.m3e_mongodb_root_user_name
    admin_password = var.m3ahe_mongodb_root_password
    backup_password = var.m3ahe_mongodb_backup_password
    port = var.m3e_mongodb_port
    enable_backup = var.enable_backup
    backup_server = var.backup_server
    enable_monitoring = var.enable_monitoring
    monitoring_server = var.monitoring_server
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_volume" "data-volume" {
  count = var.add_data_volume ? var.cluster_size : 0
  instance_id = m3_instance.mongodb_instance[count.index].id
  name = "${var.instance_name}${format("%02d", count.index + 1)}-data-volume-${random_id.unique_id.hex}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  size_in_gb = var.data_volume_size
  additional_data = {
    "volume_type" = "gp3"
    "volume_iops"  = "3000"
    "volume_throughput" = "150"
    "volume_size" = var.data_volume_size
  }

  depends_on = [m3_instance.mongodb_instance]
}

resource "m3_volume" "journal-volume" {
  count = var.add_data_volume ? var.cluster_size : 0
  instance_id = m3_instance.mongodb_instance[count.index].id
  name = "${var.instance_name}${format("%02d", count.index + 1)}-journal-volume-${random_id.unique_id.hex}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  size_in_gb = var.journal_volume_size
  additional_data = {
    "volume_type" = "gp3"
    "volume_iops"  = "3000"
    "volume_throughput" = "150"
    "volume_size" = var.journal_volume_size
  }

  depends_on = [m3_volume.data-volume]
}

variable "instance_name" {
  description = "Instance name"
  default     = "mongodbservice"
}
variable "OS_image" {
  description = "Instance OS image"
  default     = "Rocky9"
}
variable "shape" {
  description = "Instance shape"
  default     = "MEDIUM" 
}
variable "key_name" {
  description = "key_name"
}
variable "cluster_size" {
  description = "Number of Vault cluster nodes (minimum 3)"
  type        = number
  default     = 3

  validation {
    condition     = var.cluster_size >= 3  && var.cluster_size % 2 == 1
    error_message = "Cluster size must be an odd number and at least 3 to ensure proper MongoDB HA operation."
  }
}
variable "add_data_volume" {
  description = "Additional data volume"
  default = true
}
variable "data_volume_size" {
  description = "Data volume size"
  default = "20"
}
variable "journal_volume_size" {
  description = "Journal volume size"
  default = "20"
}
variable "m3e_mongodb_root_user_name" {
  description = "Created user with admin access"
  default     = "admin"
} 
variable "m3ahe_mongodb_root_password" {
  description = "Password for root login to the service"
  sensitive   = "true"
}
variable "m3ahe_mongodb_backup_password" {
  description = "Password for backup login to the service"
  sensitive   = "true"
}
variable "m3e_mongodb_port" {
  description = "MongoDB server API port"
  default     = "27017"
}
variable "hostname" {
  description = "Instance hostname"
  default     = "mongodb"
}
variable "configure_ssl" {
  description = "Enable SSL for service"
  default     = false
}
variable "use_pki_cert" {
  description = "Request certificate from Vault PKI server"
  default     = false
}
variable "vault_service_name" {
  description = "Name of Vault certification server"
  default     = "mcc-vault-server"
}

variable "enable_backup" {
  description = "Enables integration with specified Backup server"
  default     = true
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

variable "m3_tenantName" {
  description = "Tenant name"
}
variable "m3_regionName" {
  description = "Region name"
}
variable "m3_owner" {
  description = "owner"
}
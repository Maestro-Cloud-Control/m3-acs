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

resource "m3_instance" "bareos-server" {
  image = var.OS_image
  name = var.instance_name
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "bareos_server"
  additional_data = {
    add_data_volume = var.add_data_volume
    configure_ssl = var.configure_ssl
    domain = var.domain
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    backup_server_name = var.backup_server_name    
    bconsole_admin_password = var.m3ahe_bconsole_admin_password
    bconsole_restapi_password = var.m3ahe_bconsole_restapi_password
    webui_password = var.m3ahe_webui_password
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_volume" "data-volume" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.bareos-server.id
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
}

variable "instance_name" {
  description = "Instance name"
  default     = "SMCCPSBCKPS"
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
  description = "SSH Key name"
}
variable "add_data_volume" {
  description = "Additional data volume"
  default = true
}
variable "data_volume_size" {
  description = "Data volume size"
  default = "20"
}

variable "configure_ssl" {
  description = "Enable SSL/TLS for Redis service"
  default     = false
}
variable "domain" {
  description = "Domain name for instance"
  default     = "service.example.com"
}
variable "use_pki_cert" {
  description = "Request certificate from Vault PKI server"
  default     = false
}
variable "vault_service_name" {
  description = "Name of Vault certification server"
  default     = "mcc-vault-server"
}

variable "backup_server_name" {
  description = "Name of backup server"
  default     = "mcc-backup-server"
}
variable "m3ahe_bconsole_admin_password" {
  description = "Password for the bconsole admin"
  sensitive = "true"
}
variable "m3ahe_bconsole_restapi_password" {
  description = "Password for the bconsole restapi"
  sensitive = "true"
}
variable "m3ahe_webui_password" {
  description = "Password for the web UI"
  sensitive = "true"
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

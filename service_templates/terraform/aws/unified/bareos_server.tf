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
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  chef_profile = "bareos_server"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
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
  depends_on = [m3_instance.bareos-server]
}

variable "instance_name" {
  description = "Instance name"
  default     = "bareos-server"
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
  description = "SSH Key name"
}
variable "subnet_id" {
  description = "Subnet ID"
  default = "subnet-0164d58d072170dc2"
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

terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
}

provider "m3" {}

resource "m3_instance" "vault-instance" {
  image = "RHEL8_64-bit"
  name = var.instance_name
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "vault"
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size" = var.root_volume_size
    initialize_vault = var.m3e_initialize_vault
    vault_user_name = var.m3e_vault_user_name
    vault_user_password = var.m3ahe_vault_user_password
    port = var.m3e_port
    enable_autounseal = var.enable_autounseal
    configure_ssl = var.configure_ssl
    domain = var.domain
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

variable "instance_name" {
  description = "Instance name"
  default     = "vaultrhelinstance"
}
variable "shape" {
  description = "Instance shape"
  default     = "XL2"
}
variable "key_name" {
  description = "key_name"
}
variable "subnet_id" {
  description = "subnet_id"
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

variable "m3e_initialize_vault" {
  description = "Initialize Vault and create admin user with password"
  default     = true
}
variable "m3e_vault_user_name" {
  description = "Vault admin user name"
  default     = "admin"
}
variable "m3ahe_vault_user_password" {
  description = "Vault admin user password"
  sensitive   = true
}
variable "m3e_port" {
  description = "Vault API port"
  default     = "8200"
}

variable "enable_autounseal" {
  description = "Enable automated Vault unseal process"
  default     = false
}

variable "configure_ssl" {
  description = "Enable certificates generation and SSL configutarion for service"
  default     = false
}
variable "domain" {
  description = "Domain name for instance"
  default     = "vault.example.com"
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
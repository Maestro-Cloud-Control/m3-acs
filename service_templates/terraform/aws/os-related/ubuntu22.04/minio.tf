terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
}

provider "m3" {}

resource "m3_instance" "minio_instance" {
  image = "Ubuntu22.04_64-bit"
  name = var.instance_name
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "minio"
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size" = var.root_volume_size
    configure_ssl = var.configure_ssl
    minio_user_name = var.m3e_minio_user_name
    minio_user_password = var.m3ahe_minio_user_password
    minio_root_password = var.m3ah_minio_root_password
    domain = var.domain
    api_port = var.m3e_api_port
    console_port = var.m3e_console_port
    configure_kes = var.configure_kes
    vault_endpoint = var.m3e_vault_endpoint
    vault_kv_name = var.m3e_vault_kv_name
    vault_kv_path = var.m3e_vault_kv_path
    vault_auth_role_id = var.m3e_vault_auth_role_id
    vault_auth_secret_id = var.m3e_vault_auth_secret_id
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

variable "instance_name" {
  description = "Instance name"
  default     = "minioservice"
}
variable "shape" {
  description = "Instance shape"
  default     = "XL2"
}
variable "key_name" {
  description = "key_name"
}
variable "subnet_id" {
  description = "SubnetID of instance"
  default     = "subnet-0164d58d072170dc2"
}
variable "security_groups" {
  description = "Comma-separated list of security group IDs"
  default     = "sg-098f4950bf2e34dbe"
}
variable "root_volume_size" {
  description = "Root volume size"
  default     = "8"
}

variable "m3e_minio_user_name" {
  description = "Created user with admin access"
  default     = "admin"
}
variable "m3ahe_minio_user_password" {
  description = "Password for login to the service"
  sensitive   = "true"
}
variable "m3ah_minio_root_password" {
  description = "Password for root login to the service"
  sensitive   = "true"
}
variable "m3e_api_port" {
  description = "MinIO server API port"
  default     = "9000"
}
variable "m3e_console_port" {
  description = "MinIO server WebUI port"
  default     = "443"
}

variable "configure_ssl" {
  description = "Enable enhanced authentication mechanisms for created service user"
  default     = false
}
variable "domain" {
  description = "Domain name for instance"
  default     = "service.example.com"
}

variable "configure_kes" {
  description = "Enable MinIO key encryption service (KES)"
  default     = false
}
variable "m3e_vault_endpoint" {
  description = "Vault endpoint for KES integration"
  default     = "http://vault.example.com:8200"
}

variable "m3e_vault_kv_name" {
  description = "Vault secrets engine name for KES integration"
  default     = "kv"
  sensitive   = true
}
variable "m3e_vault_kv_path" {
  description = "Vault secrets path  for KES integration"
  default     = ""
  sensitive   = true
}
variable "m3e_vault_auth_role_id" {
  description = "Vault AppRole RoleID for KES integration"
  default     = ""
  sensitive   = true
}
variable "m3e_vault_auth_secret_id" {
  description = "Vault AppRole SecretID for KES integration"
  default     = ""
  sensitive   = true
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
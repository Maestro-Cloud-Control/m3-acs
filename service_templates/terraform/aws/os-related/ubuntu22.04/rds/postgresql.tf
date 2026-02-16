terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
}
provider "m3" {}

resource "m3_instance" "my-server" {
  image = "Ubuntu22.04_64-bit"
  name = var.instance_name
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_rds"
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    db_type = "postgresql"
    configure_ssl = var.configure_ssl
    postgresql_root_password = var.m3ah_postgresql_root_password
    postgresql_user_password = var.m3ahe_postgresql_user_password
    postgresql_db_name = var.m3e_postgresql_db_name
    postgresql_username = var.m3e_postgresql_username
    port = var.m3e_postgresql_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

variable "instance_name" {
  description = "Instance name"
  default     = "postgresqlinstance"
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

variable "configure_ssl" {
  description = "Enable enhanced authentication mechanisms for created database user"
  default     = false
}

variable "m3ah_postgresql_root_password" {
  description = "m3_5ah_::)Root user password"
  sensitive   = "true"
}
variable "m3e_postgresql_username" {
  description = "Created user with admin access"
  default     = "admin"
}
variable "m3ahe_postgresql_user_password" {
  description = "m3_5ahe_::)Password for the created user"
  sensitive   = "true"
}
variable "m3e_postgresql_db_name" {
  description = "Created database name"
  default   = "admin_db"
}
variable "m3e_postgresql_port" {
  description = "Created service port"
  default     = "5432"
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
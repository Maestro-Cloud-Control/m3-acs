terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
}
provider "m3" {}

resource "m3_instance" "my-server" {
  image = "RHEL8_64-bit"
  name = var.instance_name
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_rhel"
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    configure_ssl = var.configure_ssl
    domain = var.domain
    admin_user_name = var.m3e_admin_user_name
    admin_user_password = var.m3ahe_admin_user_password
    database_name = var.m3e_database_name
    user_name = var.m3e_user_name
    user_password = var.m3ahe_user_password
    port = var.m3e_service_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

# Variables

variable "instance_name" {
  description = "Instance name prefix"
  default     = "postgresqlrhelinstance"
}
variable "shape" {
  description = "Instance shape"
  default     = "XL2"
}
variable "key_name" {
  description = "m3_0_::) SSH key name to apply to instance"
}
variable "subnet_id" {
  description = "m3_1_::) SubnetID of instance"
  default     = "subnet-0164d58d072170dc2"
}
variable "security_groups" {
  description = "m3_2_::) Comma-separated list of security group IDs"
  default     = "sg-098f4950bf2e34dbe"
}
variable "root_volume_size" {
  description = "m3_3_::) Root volume size"
  default = "10"
}

variable "configure_ssl" {
  description = "m3_4_::) Enable SSL/TLS configuration for PostgreSQL"
  default     = "true"
}
variable "domain" {
  description = "m3_5_::) Domain that will be used to generate certificates (kafkaN.<domain>)"
  default     = "service.example.com"
}

variable "m3e_admin_user_name" {
  description = "m3_6e_::) PostgreSQL admin user name"
  default     = "admin"
  type        = string
}
variable "m3ahe_admin_user_password" {
  description = "m3_7ahe_::) PostgreSQL admin user password"
  sensitive   = true
}
variable "m3e_user_name" {
  description = "m3_8e_::) PostgreSQL user name with access to creating database"
  default     = "user"
  type        = string
}
variable "m3ahe_user_password" {
  description = "m3_9ahe_::) PostgreSQL user password"
  sensitive   = true
}
variable "m3e_database_name" {
  description = "m3_10e_::) Name of the database to create"
  default     = "userdb"
}
variable "m3e_service_port" {
  description = "m3_11e_::) Port for PostgreSQL service"
  default     = "5432"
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
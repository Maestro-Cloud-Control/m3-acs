terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
      version = "0.6.8"
    }
  }
}
provider "m3" {}

resource "m3_instance" "mongodb-arbiter" {
  image = "Ubuntu22.04_64-bit"
  name = "mongodbarbiter"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = "MEDIUM"
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "mongodb_arbiter"
  sub_network = var.subnet_id
  security_groups = [
    "sg-098f4950bf2e34dbe"  
  ]
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size 
  }
}

resource "m3_instance" "mongodb-primary" {
  image = "Ubuntu22.04_64-bit"
  name = "mongodbprimary"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = "MEDIUM"
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "mongodb_primary"
  security_groups = [
    "sg-098f4950bf2e34dbe"  
  ]
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size 
  }
}

resource "m3_instance" "mongodb-secondary" {
  image = "Ubuntu22.04_64-bit"
  name = "mongodbsecondary"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = "MEDIUM"
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "mongodb_secondary"
  security_groups = [
    "sg-098f4950bf2e34dbe"  
  ]
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size 
  }
}

variable "root_volume_size" {
  description = "Root volume size"
  default = "8"
}
variable "subnet_id" {
  description = "subnet_id"
  default = "subnet-0164d58d072170dc2"
}

variable "m3_tenantName" {
  description = "Tenant name"
}
variable "m3_regionName" {
  description = "Region name"
}
variable "key_name" {
  description = "key_name"
}
variable "m3_owner" {
  description = "owner"
}

# variable "m3ahe_mongodb_user_password" {
#   description = "m3_5ahe_::)Password for the created database"
#   sensitive = "true"
# }
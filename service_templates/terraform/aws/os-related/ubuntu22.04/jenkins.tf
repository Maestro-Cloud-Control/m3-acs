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
  name = "jenkins"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = "MEDIUM"
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
    sub_network = var.subnet_id
  security_groups = [
    "sg-098f4950bf2e34dbe"  
  ]
  chef_profile = "jenkins"
  additional_data = {
    login_password = var.m3ahe_login_password
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
  }
}

variable "m3ahe_login_password" {
  description = "m3_5ahe_::)Password for the created database"
  sensitive = "true"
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
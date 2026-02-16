terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
}
provider "m3" {}

resource "m3_instance" "prometheus-server" {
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
  chef_profile = "prometheus"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    webui_password = var.m3ahe_webui_password
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

variable "instance_name" {
  description = "Instance name"
  default     = "prometheusservice"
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

variable "m3ahe_webui_password" {
  description = "m3_5ahe_::)Password for the created Prometheus server auth"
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
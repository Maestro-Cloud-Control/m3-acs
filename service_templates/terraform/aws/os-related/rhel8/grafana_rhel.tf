terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
}

provider "m3" {}

resource "m3_instance" "grafana_instance" {
  image = "RHEL8_64-bit"
  name = var.instance_name
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "grafana_acs"
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

variable "instance_name" {
  description = "m3_0_::) Instance name"
  default     = "grafanarhelservice"
}
variable "shape" {
  description = "m3_1_::) Instance shape"
  default     = "XL"
}
variable "key_name" {
  description = "m3_2_::) key_name"
}
variable "subnet_id" {
  description = "m3_3_::) subnet_id"
  default = "subnet-0164d58d072170dc2"
}
variable "security_groups" {
  description = "m3_4_::) Comma-separated list of security group IDs"
  default     = "sg-098f4950bf2e34dbe"
}
variable "root_volume_size" {
  description = "m3_5_::) Root volume size"
  default = "10"
}

variable "m3_tenantName" {
  description = "m3_6_::) Tenant name"
}
variable "m3_regionName" {
  description = "m3_7_::) Region name"
}
variable "m3_owner" {
  description = "m3_8_::) owner"
}
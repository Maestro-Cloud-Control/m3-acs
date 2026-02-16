terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
}

provider "m3" {}

resource "m3_instance" "k8s_master" {
  image          = "Ubuntu22.04_64-bit"
  name           = "${var.instance_name}01"
  region         = var.m3_regionName
  tenant         = var.m3_tenantName
  shape          = var.shape
  enable_chef    = true
  key            = var.key_name
  owner          = var.m3_owner
  sub_network    = var.subnet_id
  security_groups = split(",", var.security_groups)
  chef_profile   = "k8s_master"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_instance" "k8s_node" {
  for_each = { for i in range(var.k8s_nodes_amount - 1) : i => "${var.instance_name}${format("%02d", i + 2)}" }

  image          = "Ubuntu22.04_64-bit"
  name           = each.value
  region         = var.m3_regionName
  tenant         = var.m3_tenantName
  shape          = var.shape
  enable_chef    = true
  key            = var.key_name
  owner          = var.m3_owner
  sub_network    = var.subnet_id
  security_groups = split(",", var.security_groups)
  chef_profile   = "k8s_node"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.k8s_master]
}

variable "instance_name" {
  description = "Instances name prefix"
  default = "k8sclusternode"
}
variable "shape" {
  description = "Instance shape"
  default = "XL2"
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
  default = "8"
}

variable "k8s_nodes_amount" {
  description = "The number of nodes to create for k8s"
  type        = number
  default     = 3
  validation {
    condition     = var.k8s_nodes_amount >= 1
    error_message = "The number of nodes (k8s_nodes_amount) must be at least 1."
  }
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
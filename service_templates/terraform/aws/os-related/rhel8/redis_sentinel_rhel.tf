terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
}

provider "m3" {}

resource "m3_instance" "redis_sentinel_node1" {
  image = "RHEL8_64-bit"
  name = "${var.instance_name}01"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  chef_profile = "redis_sentinel_master"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    auth_password = var.m3ahe_auth_password
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_instance" "redis_sentinel_node2" {
  image = "RHEL8_64-bit"
  name = "${var.instance_name}02"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  chef_profile = "redis_sentinel_replica"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    auth_password = var.m3ahe_auth_password
    master_node_id = m3_instance.redis_sentinel_node1.id
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.redis_sentinel_node1]
}

resource "m3_instance" "redis_sentinel_node3" {
  image = "RHEL8_64-bit"
  name = "${var.instance_name}03"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  chef_profile = "redis_sentinel_replica"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    auth_password = var.m3ahe_auth_password
    master_node_id = m3_instance.redis_sentinel_node1.id
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.redis_sentinel_node1]
}

variable "instance_name" {
  description = "Instance name prefix"
  default     = "redisclusternode"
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

variable "m3ahe_auth_password" {
  description = "m3_5ahe_::)Password for the created Redis server replication auth"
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
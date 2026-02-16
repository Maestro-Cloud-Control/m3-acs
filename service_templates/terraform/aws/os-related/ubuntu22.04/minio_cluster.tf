terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
}

provider "m3" {}

provider "random" {}

resource "random_id" "unique_id" {
  byte_length = 8
}

resource "m3_instance" "minio_instance_1" {
  image = "Ubuntu22.04_64-bit"
  name = "${var.instance_name}01"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "minio_cluster"
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    minio_user_name = var.m3e_minio_user_name
    minio_user_password = var.m3ahe_minio_user_password
    minio_root_password = var.m3ah_minio_root_password
    unique_id = random_id.unique_id.hex
    node_id = "1"
    domain = var.domain
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_instance" "minio_instance_2" {
  image = "Ubuntu22.04_64-bit"
  name = "${var.instance_name}02"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "minio_cluster"
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    minio_user_name = var.m3e_minio_user_name
    minio_user_password = var.m3ahe_minio_user_password
    minio_root_password = var.m3ah_minio_root_password
    unique_id = random_id.unique_id.hex
    node_id = "2"
    domain = var.domain
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_instance" "minio_instance_3" {
  image = "Ubuntu22.04_64-bit"
  name = "${var.instance_name}03"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "minio_cluster"
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    minio_user_name = var.m3e_minio_user_name
    minio_user_password = var.m3ahe_minio_user_password
    minio_root_password = var.m3ah_minio_root_password
    unique_id = random_id.unique_id.hex
    node_id = "3"
    domain = var.domain
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_instance" "minio_instance_4" {
  image = "Ubuntu22.04_64-bit"
  name = "${var.instance_name}04"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "minio_cluster"
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    minio_user_name = var.m3e_minio_user_name
    minio_user_password = var.m3ahe_minio_user_password
    minio_root_password = var.m3ah_minio_root_password
    unique_id = random_id.unique_id.hex
    node_id = "4"
    domain = var.domain
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}


variable "instance_name" {
  description = "Instance name prefix"
  default     = "minioclusternode"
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
variable "m3ah_minio_root_password" {
  description = "Password for login to the service"
  sensitive = "true"
}
variable "m3ahe_minio_user_password" {
  description = "Password for login to the service"
  sensitive = "true"
}
variable "domain" {
  description = "Domain name for instance"
  default     = "service.example.com"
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
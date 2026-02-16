terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
} 
provider "m3" {}

resource "m3_instance" "strapiio-instance" {
  image = "Ubuntu22.04_64-bit"
  name = var.instance_name
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  sub_network = var.subnet_id 
  security_groups = split(",", var.security_groups)
  chef_profile = "strapiio"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    db_host = var.db_host
    db_port = var.db_port
    db_name = var.db_name
    db_username = var.db_username
    db_password = var.db_password
    git_url = var.git_https_url
    git_username = var.git_username
    git_token = var.git_token
    git_branch = var.git_branch
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

variable "instance_name" {
  description = "Instance name"
  default     = "strapiioservice"
}
variable "shape" {
  description = "Instance shape"
  default     = "XL3"
}
variable "key_name" {
  description = "key_name"
}
variable "subnet_id" {
  default = "subnet-0164d58d072170dc2"
  description = "subnet_id"
}
variable "security_groups" {
  description = "Comma-separated list of security group IDs"
  default     = "sg-098f4950bf2e34dbe"
}
variable "root_volume_size" {
  description = "Root volume size"
  default = "8"
}

variable "db_host" {
  default = "-"
  description = "Database host"
}
variable "db_port" {
  default = "-"
  description = "Database port"
}
variable "db_name" {
  default = "-"
  description = "Database name"
}
variable "db_username" {
  default = "-"
  description = "Database username"
}
variable "db_password" {
  default = "-"
  description = "Database password"
}
variable "git_https_url" {
  default = "-"
  description = "Git repo URL"
}
variable "git_username" {
  default = "username"
  description = "Git username"
}
variable "git_token" {
  default = "-"
  description = "Git token"
}
variable "git_branch" {
  default = "develop"
  description = "Git branch"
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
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
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  chef_profile = "elastic_stack"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    elastic_super_password = var.m3ahe_elastic_super_password
    kibana_admin_password = var.m3ahe_kibana_admin_password
    kibana_viewer_password = var.m3ahe_kibana_viewer_password
    logstash_password = var.m3ahe_logstash_password
    external_writer_password = var.m3ahe_external_writer_password
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

variable "instance_name" {
  description = "Instance name"
  default     = "elasticstackservice"
}
variable "shape" {
  description = "Instance shape"
  default     = "XL3"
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

variable "m3ahe_elastic_super_password" {
  description = "Password for \"elastic\" superuser"
  sensitive = "true"
}
variable "m3ahe_kibana_admin_password" {
  description = "Password for \"kibana_admin\" admin user webUI"
  sensitive = "true"
}
variable "m3ahe_kibana_viewer_password" {
  description = "Password for \"kibana_viewer\" read only user webUI"
  sensitive = "true"
}
variable "m3ahe_logstash_password" {
  description = "Password for \"logstash\" - elasticsearch connection"
  sensitive = "true"
}
variable "m3ahe_external_writer_password" {
  description = "Password for \"external_writer\" writing logs to elsaticsearch"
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
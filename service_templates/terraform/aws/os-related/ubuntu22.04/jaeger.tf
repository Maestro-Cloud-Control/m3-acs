terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
      version = "0.6.8"
    }
  }
}

provider "m3" {}

resource "m3_instance" "jaeger_instance" {
  image = "Ubuntu22.04_64-bit"
  name = "jaegerinstance"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = "SMALL"
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "jaeger"
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size" = var.root_volume_size
    configure_ssl = var.configure_ssl
    domain = var.domain
    query_port = var.m3e_query_port
    password = var.m3ahe_password
    elasticsearch_url = var.m3e_elasticsearch_url
  }
}

variable "key_name" {
  description = "key_name"
}
variable "root_volume_size" {
  description = "Root volume size"
  default     = "8"
}
variable "subnet_id" {
  description = "SubnetID of instance"
  default     = "subnet-0164d58d072170dc2"
}
variable "security_groups" {
  description = "Comma-separated list of security group IDs"
  default     = "sg-098f4950bf2e34dbe"
}

variable "configure_ssl" {
  description = "Enable SSL/TLS for Jaeger services"
  default     = false
}
variable "domain" {
  description = "Domain name for instance"
  default     = "service.example.com"
}

variable "m3e_query_port" {
  description = "Jaeger Query UI port"
  default     = "16686"
}
variable "m3ahe_password" {
  description = "Password for 'admin' user (Jaeger UI authentication)"
  sensitive   = true
}
variable "m3e_elasticsearch_url" {
  description = "Elasticsearch URL to use as backend storage"
  type = string
  default = "-"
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

terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
}

provider "m3" {}

resource "m3_instance" "apm_server_instance" {
  image = var.OS_image
  name = var.instance_name
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "apm_server"
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size" = var.root_volume_size
    configure_ssl = var.configure_ssl
    domain = var.domain
    configure_existing_elastic_stack = var.configure_existing_elastic_stack
    monitoring_server = var.monitoring_server
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

variable "instance_name" {
  description = "Instance name"
  default     = "apmservice"
}
variable "OS_image" {
  description = "Instance OS image"
  default     = "Ubuntu22.04_64-bit"
}
variable "shape" {
  description = "Instance shape"
  default     = "MEDIUM"
}
variable "key_name" {
  description = "SSH Key name"
}
variable "subnet_id" {
  description = "Subnet ID"
  default = "subnet-0164d58d072170dc2"
}
variable "security_groups" {
  description = "Comma-separated list of security group IDs"
  default     = "sg-098f4950bf2e34dbe"
}
variable "root_volume_size" {
  description = "Root volume size in GB"
  default = "10"
}

variable "configure_ssl" {
  description = "Enable SSL/TLS for APM Server"
  default     = false
}
variable "domain" {
  description = "Domain name for instance"
  default     = "service.example.com"
}

variable "configure_existing_elastic_stack" {
  description = "Configure APM Server to connect to existing Elastic Stack monitoring service"
  default     = true
}
variable "monitoring_server" {
  description = "Name of Elastic Stack monitoring service (used when configure_existing_elastic_stack=true)"
  default     = "mcc-monitoring-service"
}

variable "m3_tenantName" {
  description = "Tenant name"
}
variable "m3_regionName" {
  description = "Region name"
}
variable "m3_owner" {
  description = "Owner"
}

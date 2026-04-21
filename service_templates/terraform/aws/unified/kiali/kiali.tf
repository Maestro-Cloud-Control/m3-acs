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

resource "m3_instance" "kiali_instance" {
  image = var.OS_image
  name = var.instance_name
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "kiali"
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size" = var.root_volume_size
    cluster_name = var.cluster_name
    server_address = var.cluster_server_address
    tls_enabled = var.cluster_tls_enabled
    ca_cert = var.cluster_ca_cert
    token = var.cluster_access_token
    prometheus_url = var.prometheus_url
    prometheus_admin_username = var.prometheus_admin_username
    prometheus_admin_password = var.prometheus_admin_password
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

variable "instance_name" {
  description = "Instance name"
  default     = "kialiservice"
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
  default     = "10"
}

variable "domain" {
  description = "Domain name for instance"
  default     = "service.example.com"
}

variable "prometheus_url" {
  description = "Prometheus server url"
  sensitive   = "true"
}
variable "prometheus_admin_username" {
  description = "Username for root login to the prometheus"
  sensitive   = "true"
}
variable "prometheus_admin_password" {
  description = "Password for root login to the prometheus"
  sensitive   = "true"
}

variable "cluster_name" {
  description = "Cluster name"
  sensitive   = "true"
}
variable "cluster_server_address" {
  description = "Cluster server address"
  sensitive   = "true"
}
variable "cluster_tls_enabled" {
  description = "Cluster tls connection enabled"
  sensitive   = "true"
}
variable "cluster_ca_cert" {
  description = "CA cert for cluster connection"
  sensitive   = "true"
}
variable "cluster_access_token" {
  description = "SA token for cluster accces"
  sensitive   = "true"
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
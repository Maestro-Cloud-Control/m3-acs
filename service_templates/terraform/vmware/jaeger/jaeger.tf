terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
}

provider "m3" {}

resource "m3_instance" "jaeger_instance" {
  image = var.OS_image
  name = var.instance_name
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "jaeger"
  additional_data = {
    hostname = var.hostname
    domain = var.domain  
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    query_port = var.m3e_query_port
    password = var.m3ahe_password
    elasticsearch_url = var.m3e_elasticsearch_url
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

variable "instance_name" {
  description = "Instance name"
  default     = "jaegerinstance"
}
variable "OS_image" {
  description = "Instance OS image"
  default     = "Rocky9"
}
variable "shape" {
  description = "Instance shape"
  default     = "SMALL"
}
variable "key_name" {
  description = "key_name"
}

variable "hostname" {
  description = "Instance hostname"
  default     = "jaeger"
}
variable "domain" {
  description = "Instance domain"
  default     = "example.com"
}
variable "configure_ssl" {
  description = "Enable SSL for service"
  default     = false
}
variable "use_pki_cert" {
  description = "Request certificate from Vault PKI server"
  default     = false
}
variable "vault_service_name" {
  description = "Name of Vault certification server"
  default     = "mcc-vault-server"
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

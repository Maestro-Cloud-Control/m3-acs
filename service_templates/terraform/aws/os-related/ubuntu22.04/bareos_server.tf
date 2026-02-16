terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
      version = "0.6.7"
    }
  }
}

provider "m3" {}

resource "m3_instance" "bareos_server" {
  image = "Ubuntu22.04_64-bit"
  name = "bareosserver"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = "MEDIUM"
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner 
  chef_profile = "bareos_server"
  additional_data = {
    webui_password = var.m3ahe_webui_password
    bconsole_admin_password = var.m3ahe_bconsole_admin_password
    bconsole_restapi_password = var.m3ahe_bconsole_restapi_password
  }
}

variable "m3ahe_bconsole_admin_password" {
  description = "m3_5ahe_::)Password for the bconsole admin"
  sensitive = "true"
}

variable "m3ahe_bconsole_restapi_password" {
  description = "m3_5ahe_::)Password for the bconsole restapi"
  sensitive = "true"
}

variable "m3ahe_webui_password" {
  description = "m3_5ahe_::)Password for the web UI"
  sensitive = "true"
}

variable "m3_tenantName" {
  description = "Tenant name"
}
variable "m3_regionName" {
  description = "Region name"
}
variable "key_name" {
  description = "key_name"
}
variable "m3_owner" {
  description = "owner"
}

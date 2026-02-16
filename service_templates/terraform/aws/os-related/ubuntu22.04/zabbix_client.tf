provider "m3" {}
 
resource "m3_instance" "my-server" {
  image = "Ubuntu22.04_64-bit"
  name = "zabbixclient"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = "MEDIUM"
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "zabbix_client"
}
 
variable "m3_tenantName" {
  description = "Tenant name"
}

variable "key_name" {
  description = "key_name"
}

variable "m3_owner" {
  description = "owner"
}

variable "m3_regionName" {
  description = "Region name"
}
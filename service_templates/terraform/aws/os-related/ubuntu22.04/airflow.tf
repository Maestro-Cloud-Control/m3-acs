provider "m3" {}

resource "m3_instance" "apache-airflow" {
  image = "Ubuntu22.04_64-bit"
  name = "apacheairflow"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = "MEDIUM"
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "apache_airflow"
  additional_data = {
    mysql_root_password = var.m3ahe_mysql_root_password
    mysql_user_password = var.m3ahe_mysql_user_password
    login_password = var.m3ahe_login_password
  }
}

variable "m3ahe_login_password" {
  description = "m3_5ahe_::)Password for the created database"
  sensitive = "true"
}
variable "m3ahe_mysql_root_password" {
  description = "Password for root DB user"
  sensitive = "true"
}
variable "m3ahe_mysql_user_password" {
  description = "Password for airflow DB user"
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

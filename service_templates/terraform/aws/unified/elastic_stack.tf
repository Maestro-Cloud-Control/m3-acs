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

resource "m3_instance" "elastic_stack" {
  image = var.OS_image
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
    add_data_volume = var.add_data_volume
    elastic_super_password = var.m3ahe_elastic_super_password
    kibana_admin_password = var.m3ahe_kibana_admin_password
    kibana_viewer_password = var.m3ahe_kibana_viewer_password
    logstash_password = var.m3ahe_logstash_password
    external_writer_password = var.m3ahe_external_writer_password
    enable_backup = var.enable_backup
    snapshot_storage_uri = var.m3e_snapshot_storage_uri
    snapshot_storage_bucket = var.m3e_snapshot_storage_bucket
    snapshot_storage_access_key = var.m3e_snapshot_storage_access_key
    snapshot_storage_secret_key = var.m3e_snapshot_storage_secret_key
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_volume" "data-volume" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.elastic_stack.id
  name = "${var.instance_name}-data-volume-${random_id.unique_id.hex}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  size_in_gb = var.data_volume_size
  additional_data = {
    "volume_type" = "gp3"
    "volume_iops"  = "3000"
    "volume_throughput" = "150"
    "volume_size" = var.data_volume_size
  }
}

variable "instance_name" {
  description = "Instance name"
  default     = "elasticstackservice"
}
variable "OS_image" {
  description = "Instance OS image"
  default     = "Ubuntu22.04_64-bit"
}
variable "shape" {
  description = "Instance shape"
  default     = "XL2"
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
  default = "10"
}
variable "add_data_volume" {
  description = "Additional data volume"
  default = true
}
variable "data_volume_size" {
  description = "Data volume size"
  default = "20"
}

variable "m3ahe_elastic_super_password" {
  description = "Password for 'elastic' superuser"
  sensitive = "true"
}
variable "m3ahe_kibana_admin_password" {
  description = "Password for 'kibana_admin' admin user webUI"
  sensitive = "true"
}
variable "m3ahe_kibana_viewer_password" {
  description = "Password for 'kibana_viewer' read only user webUI"
  sensitive = "true"
}
variable "m3ahe_logstash_password" {
  description = "Password for 'logstash' - elasticsearch connection"
  sensitive = "true"
}
variable "m3ahe_external_writer_password" {
  description = "Password for 'external_writer' writing logs to elsaticsearch"
  sensitive = "true"
}

variable "enable_backup" {
  description = "Enables integration with specified Backup server"
  default     = true
}
variable "m3e_snapshot_storage_uri" {
  description = "Shapshot repository Storage URI"
  default     = "http://storage.example.com:9000"
}
variable "m3e_snapshot_storage_bucket" {
  description = "Shapshot repository Storage bucket name"
  default     = "elasticsearch-shapshot-repository"
}
variable "m3e_snapshot_storage_access_key" {
  description = "Shapshot repository Storage access key"
  sensitive   = true
}
variable "m3e_snapshot_storage_secret_key" {
  description = "Shapshot repository Storage secret key"
  sensitive   = true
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
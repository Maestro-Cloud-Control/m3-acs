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

resource "m3_instance" "elastic_stack_instance_1" {
  image = var.OS_image
  name = "${var.instance_name}01"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "elastic_stack_monitoring"
  sub_network = split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    configure_ssl = "true"
    domain = var.domain  
    add_data_volume = var.add_data_volume
    unique_id = random_id.unique_id.hex
    node_id = "1"
    elastic_super_password = var.m3ahe_elastic_super_password
    kibana_system_password = var.m3ahe_kibana_system_password
    kibana_admin_password = var.m3ahe_kibana_admin_password
    kibana_viewer_password = var.m3ahe_kibana_viewer_password
    beats_writer_password = var.m3ahe_beats_writer_password
    monitoring_server_name = var.m3e_monitoring_server_name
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

resource "m3_instance" "elastic_stack_instance_2" {
  image = var.OS_image
  name = "${var.instance_name}02"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "elastic_stack_monitoring"
  sub_network = length(split(",", var.subnet_id)) > 1 ? split(",", var.subnet_id)[1] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    configure_ssl = "true"
    domain = var.domain  
    add_data_volume = var.add_data_volume
    unique_id = random_id.unique_id.hex
    node_id = "2"
    elastic_super_password = var.m3ahe_elastic_super_password
    kibana_system_password = var.m3ahe_kibana_system_password
    kibana_admin_password = var.m3ahe_kibana_admin_password
    kibana_viewer_password = var.m3ahe_kibana_viewer_password
    beats_writer_password = var.m3ahe_beats_writer_password
    monitoring_server_name = var.m3e_monitoring_server_name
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

resource "m3_instance" "kibana_instance" {
  image = var.OS_image
  name = "${var.instance_name}-kibana"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "elastic_stack_monitoring"
  sub_network = length(split(",", var.subnet_id)) > 2 ? split(",", var.subnet_id)[2] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    configure_ssl = "true"
    domain = var.domain
    unique_id = random_id.unique_id.hex
    node_id = "3"
    kibana_admin_password = var.m3ahe_kibana_admin_password
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_volume" "data-volume-1" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.elastic_stack_instance_1.id
  name = "${var.instance_name}01-data-volume-${random_id.unique_id.hex}"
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

resource "m3_volume" "data-volume-2" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.elastic_stack_instance_2.id
  name = "${var.instance_name}02-data-volume-${random_id.unique_id.hex}"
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
  description = "Instance name prefix"
  default     = "elasticclusternode"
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
  description = "Comma-separated list of subnet IDs (subnet1 or subnet1,subnet2,subnet3,subnet4)"
  default     = "subnet-0164d58d072170dc2"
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

variable "m3e_monitoring_server_name" {
  description = "Name of monitoring service, used for PaaS deployment"
  default = "mcc-monitoring-service"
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
variable "m3ahe_beats_writer_password" {
  description = "Password for \"beats_writer\" user for Filebeat/Metricbeat"
  sensitive = "true"
}

variable "domain" {
  description = "Domain name for instance"
  default     = "service.example.com"
}

variable "enable_backup" {
  description = "Enables integration with specified Backup server"
  default = false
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
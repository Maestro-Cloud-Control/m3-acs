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

resource "m3_instance" "powerdns_instance" {
  image = var.os_image
  name = var.instance_name
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "powerdns"
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size" = var.root_volume_size
    add_data_volume = var.add_data_volume
    db_password = var.m3ah_db_password
    api_key = var.m3ahe_api_key
    external_dns_servers = var.external_dns_servers
    enable_backup = var.enable_backup
    backup_server = var.backup_server
    enable_monitoring = var.enable_monitoring
    monitoring_server = var.monitoring_server
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_volume" "data-volume" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.powerdns_instance.id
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
  default     = "powerdns"
}
variable "os_image" {
  description = "Instance OS image"
  default     = "Ubuntu22.04_64-bit"
}
variable "shape" {
  description = "Instance shape"
  default     = "SMALL"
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
variable "add_data_volume" {
  description = "Additional data volume"
  default = true
}
variable "data_volume_size" {
  description = "Data volume size"
  default = "20"
}

variable "m3ah_db_password" {
  description = "PostgreSQL PowerDNS database password"
  sensitive   = "true"
}
variable "m3ahe_api_key" {
  description = "PowerDNS API key"
  sensitive   = "true"
}
variable "external_dns_servers" {
  description = "External DNS servers"
  default     = "1.1.1.1;8.8.8.8"
}

variable "enable_backup" {
  description = "Enables integration with specified Backup server"
  default     = true
}
variable "backup_server" {
  description = "Name of Bareos server where new instance will be registered"
  default     = "mcc-backup-server"
}
variable "enable_monitoring" {
  description = "Enables integration with specified Backup server"
  default     = false
}
variable "monitoring_server" {
  description = "Name of Bareos server where new instance will be registered"
  default     = "mcc-monitoring-service"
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

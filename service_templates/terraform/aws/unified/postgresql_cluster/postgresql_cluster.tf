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

# PostgreSQL Master
resource "m3_instance" "postgresql-master" {
  image = var.OS_image
  name = "${var.instance_name}01"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_cluster"
  sub_network = split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    groupIdentifier = var.instance_name
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = var.add_data_volume
    unique_id = random_id.unique_id.hex
    node_id = "1"
    domain = var.domain
    configure_ssl = var.configure_ssl
    replication_password = var.m3ah_replication_password
    admin_user_name = var.m3e_admin_user_name
    admin_user_password = var.m3ahe_admin_user_password
    port = var.m3e_service_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

# PostgreSQL Replica 1
resource "m3_instance" "postgresql-replica1" {
  image = var.OS_image
  name = "${var.instance_name}02"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_cluster"
  sub_network = length(split(",", var.subnet_id)) > 1 ? split(",", var.subnet_id)[1] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = var.add_data_volume
    unique_id = random_id.unique_id.hex
    node_id = "2"
    domain = var.domain
    configure_ssl = var.configure_ssl
    replication_password = var.m3ah_replication_password
    port = var.m3e_service_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.postgresql-master]
}

# PostgreSQL Replica 2
resource "m3_instance" "postgresql-replica2" {
  image = var.OS_image
  name = "${var.instance_name}03"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_cluster"
  sub_network = length(split(",", var.subnet_id)) > 2 ? split(",", var.subnet_id)[2] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = var.add_data_volume
    unique_id = random_id.unique_id.hex
    node_id = "3"
    domain = var.domain
    configure_ssl = var.configure_ssl
    replication_password = var.m3ah_replication_password
    port = var.m3e_service_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.postgresql-master]
}

resource "m3_volume" "data-volume-01" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.postgresql-master.id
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

resource "m3_volume" "data-volume-02" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.postgresql-replica1.id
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

resource "m3_volume" "data-volume-03" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.postgresql-replica2.id
  name = "${var.instance_name}03-data-volume-${random_id.unique_id.hex}"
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

# Variables

variable "instance_name" {
  description = "Instance name prefix"
  default     = "postgresql-ha-node"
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
  description = "SSH key name to apply to instance"
}
variable "subnet_id" {
  description = "Comma-separated list of subnet IDs (subnet1 or subnet1,subnet2,subnet3)"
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

variable "configure_ssl" {
  description = "Enable SSL/TLS configuration for PostgreSQL"
  default     = "true"
}
variable "domain" {
  description = "Domain that will be used to generate certificates (kafkaN.<domain>)"
  default     = "service.example.com"
}

variable "m3e_admin_user_name" {
  description = "PostgreSQL admin user name"
  default     = "admin"
  type        = string
}
variable "m3ahe_admin_user_password" {
  description = "PostgreSQL admin user password"
  sensitive   = true
}
variable "m3e_service_port" {
  description = "Port for PostgreSQL service"
  default     = "5432"
}
variable "m3ah_replication_password" {
  description = "PostgreSQL replication user password (autogenerated)"
  sensitive   = true
}

variable "m3_regionName" {
  description = "Region name"
  type        = string
}
variable "m3_tenantName" {
  description = "Tenant name"
  type        = string
}
variable "m3_owner" {
  description = "Owner"
  type        = string
}
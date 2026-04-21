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

resource "m3_instance" "redis_sentinel_node1" {
  image = var.OS_image
  name = "${var.instance_name}01"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  sub_network = split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  chef_profile = "redis_sentinel_master"
  additional_data = {
    groupIdentifier = var.instance_name
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = var.add_data_volume
    unique_id = random_id.unique_id.hex
    node_id = "1"
    configure_ssl = var.configure_ssl
    domain = var.domain
    auth_password = var.m3ahe_auth_password
    port = var.m3e_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_instance" "redis_sentinel_node2" {
  image = var.OS_image
  name = "${var.instance_name}02"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  sub_network = length(split(",", var.subnet_id)) > 1 ? split(",", var.subnet_id)[1] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  chef_profile = "redis_sentinel_replica"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = var.add_data_volume
    unique_id = random_id.unique_id.hex
    node_id = "2"
    configure_ssl = var.configure_ssl
    domain = var.domain
    auth_password = var.m3ahe_auth_password
    port = var.m3e_port
    master_node_id = m3_instance.redis_sentinel_node1.id
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.redis_sentinel_node1]
}

resource "m3_instance" "redis_sentinel_node3" {
  image = var.OS_image
  name = "${var.instance_name}03"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  sub_network = length(split(",", var.subnet_id)) > 2 ? split(",", var.subnet_id)[2] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  chef_profile = "redis_sentinel_replica"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = var.add_data_volume
    unique_id = random_id.unique_id.hex
    node_id = "3"
    configure_ssl = var.configure_ssl
    domain = var.domain
    auth_password = var.m3ahe_auth_password
    port = var.m3e_port
    master_node_id = m3_instance.redis_sentinel_node1.id
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.redis_sentinel_node1]
}

resource "m3_volume" "redis-volume-1" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.redis_sentinel_node1.id
  name = "${var.instance_name}-data-volume-1-${random_id.unique_id.hex}"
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

resource "m3_volume" "redis-volume-2" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.redis_sentinel_node2.id
  name = "${var.instance_name}-data-volume-2-${random_id.unique_id.hex}"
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

resource "m3_volume" "redis-volume-3" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.redis_sentinel_node3.id
  name = "${var.instance_name}-data-volume-3-${random_id.unique_id.hex}"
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
  default     = "redisclusternode"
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
variable "m3e_port" {
  description = "Redis server port"
  default     = "6379"
}

variable "configure_ssl" {
  description = "Enable SSL/TLS for Redis service"
  default     = false
}
variable "domain" {
  description = "Domain name for instance"
  default     = "service.example.com"
}

variable "m3ahe_auth_password" {
  description = "Password for the created Redis server replication auth"
  sensitive = "true"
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
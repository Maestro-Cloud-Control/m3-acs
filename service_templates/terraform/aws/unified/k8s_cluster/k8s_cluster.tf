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

resource "m3_instance" "k8s_haproxy_node" {
  count = var.enable_haproxy ? 1 : 0
  image = var.os_image
  name = "${var.instance_name}-haproxy-load-balancer"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = "SMALL"
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "k8s_cluster"
  sub_network = length(split(",", var.subnet_id)) > count.index ? split(",", var.subnet_id)[count.index] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size" = "10"
    add_data_volume = "false"
    cluster_size = var.server_cluster_size + var.worker_cluster_size + (var.enable_haproxy ? 1 : 0)
    unique_id = random_id.unique_id.hex
    node_id = "haproxy"
    hostname = var.haproxy_hostname
    domain = var.haproxy_domain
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

resource "m3_instance" "k8s_server_node" {
  count = var.server_cluster_size
  image = var.os_image
  name = "${var.instance_name}-server-node${count.index + 1}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.server_shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "k8s_cluster"
  sub_network = length(split(",", var.subnet_id)) > count.index ? split(",", var.subnet_id)[count.index] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size" = var.server_root_volume_size
    add_data_volume = tostring(var.server_add_data_volume)
    cluster_size = var.server_cluster_size + var.worker_cluster_size + (var.enable_haproxy ? 1 : 0)
    unique_id = random_id.unique_id.hex
    node_id = "server${count.index + 1}"
    enable_haproxy = var.enable_haproxy
    hostname = "${var.server_hostname}${count.index + 1}"
    domain = var.domain
    token1 = var.m3ah_token1
    token2 = var.m3ah_token2
    enable_backup = var.enable_backup
    backup_server = var.backup_server
    enable_monitoring = var.enable_monitoring
    monitoring_server = var.monitoring_server
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.k8s_haproxy_node]
}

resource "m3_instance" "k8s_worker_node" {
  count = var.worker_cluster_size
  image = var.os_image
  name = "${var.instance_name}-worker-node${count.index + 1}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.worker_shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "k8s_cluster"
  sub_network = length(split(",", var.subnet_id)) > count.index ? split(",", var.subnet_id)[count.index] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size" = var.worker_root_volume_size
    add_data_volume = tostring(var.worker_add_data_volume)
    cluster_size = var.server_cluster_size + var.worker_cluster_size + (var.enable_haproxy ? 1 : 0)
    unique_id = random_id.unique_id.hex
    node_id = "worker${count.index + 1}"
    hostname = "${var.worker_hostname}${count.index + 1}"
    domain = var.domain
    token1 = var.m3ah_token1
    token2 = var.m3ah_token2
    enable_backup = var.enable_backup
    backup_server = var.backup_server
    enable_monitoring = var.enable_monitoring
    monitoring_server = var.monitoring_server
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.k8s_haproxy_node]
}

resource "m3_volume" "server_data_volume" {
  count = var.server_add_data_volume ? var.server_cluster_size : 0
  instance_id = m3_instance.k8s_server_node[count.index].id
  name = "${var.instance_name}-server${count.index + 1}-data-volume-${random_id.unique_id.hex}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  size_in_gb = var.server_data_volume_size
  additional_data = {
    "volume_type" = "gp3"
    "volume_iops" = "3000"
    "volume_throughput" = "150"
    "volume_size" = var.server_data_volume_size
  }
}

resource "m3_volume" "worker_data_volume" {
  count = var.worker_add_data_volume ? var.worker_cluster_size : 0
  instance_id = m3_instance.k8s_worker_node[count.index].id
  name = "${var.instance_name}-worker${count.index + 1}-data-volume-${random_id.unique_id.hex}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  size_in_gb = var.worker_data_volume_size
  additional_data = {
    "volume_type" = "gp3"
    "volume_iops" = "3000"
    "volume_throughput" = "150"
    "volume_size" = var.worker_data_volume_size
  }
}

variable "instance_name" {
  description = "Instance name prefix"
  default     = "k8s"
}
variable "os_image" {
  description = "Instance OS image"
  default     = "Ubuntu22.04_64-bit"
}
variable "server_shape" {
  description = "Server instance shape"
  default     = "XL2"
}
variable "worker_shape" {
  description = "Worker instance shape"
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
variable "server_root_volume_size" {
  description = "Server root volume size"
  default     = "10"
}
variable "worker_root_volume_size" {
  description = "Worker root volume size"
  default     = "10"
}
variable "server_add_data_volume" {
  description = "Attach data volume to server nodes"
  type        = bool
  default     = true
}
variable "worker_add_data_volume" {
  description = "Attach data volume to worker nodes"
  type        = bool
  default     = true
}
variable "server_data_volume_size" {
  description = "Server data volume size"
  default     = "20"
}
variable "worker_data_volume_size" {
  description = "Worker data volume size"
  default     = "20"
}

variable "enable_haproxy" {
  description = "Enable HAProxy node deployment"
  type        = bool
  default     = true
}

variable "server_cluster_size" {
  description = "Number of server nodes (must be odd, >= 1)"
  type        = number
  default     = 3
  validation {
    condition     = var.server_cluster_size >= 1 && var.server_cluster_size % 2 == 1
    error_message = "server_cluster_size must be an odd number and >= 1."
  }
}
variable "worker_cluster_size" {
  description = "Number of worker nodes (can be 0)"
  type        = number
  default     = 0
  validation {
    condition     = var.worker_cluster_size >= 0
    error_message = "worker_cluster_size must be >= 0."
  }
}

variable "haproxy_hostname" {
  description = "Hostname for HAProxy"
  default     = "k8s-haproxy"
}
variable "server_hostname" {
  description = "Hostname prefix for server nodes"
  default     = "k8s-server"
}
variable "worker_hostname" {
  description = "Hostname prefix for worker nodes"
  default     = "k8s-worker"
}
variable "domain" {
  description = "Domain name for server and worker instances"
  default     = "example.com"
}
variable "haproxy_domain" {
  description = "Domain name for haproxy instance"
  default     = "example.com"
}

variable "m3ah_token1" {
  description = "RKE token part 1"
  sensitive = true
}
variable "m3ah_token2" {
  description = "RKE token part 2"
  sensitive = true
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
  default     = true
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
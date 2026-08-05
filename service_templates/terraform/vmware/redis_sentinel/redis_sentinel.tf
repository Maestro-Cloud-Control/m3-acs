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

resource "m3_instance" "redis_sentinel" {
  count = var.cluster_size
  image = var.OS_image
  name = "${var.instance_name}${count.index + 1}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "redis_sentinel"
  additional_data = {
    add_data_volume = var.add_data_volume
    cluster_size = var.cluster_size
    unique_id = random_id.unique_id.hex
    node_id = tostring(count.index + 1)
    hostname = "${var.hostname}${count.index + 1}"
    domain = "example.com"
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    setup_haproxy = var.setup_haproxy
    auth_password = var.m3ahe_auth_password
    port = var.m3e_port
    enable_monitoring = var.enable_monitoring
    monitoring_server = var.monitoring_server
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_instance" "redis_sentinel_haproxy" {
  count = var.setup_haproxy ? 1 : 0
  image = var.OS_image
  name = "${var.instance_name}-haproxy"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.haproxy_shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "redis_sentinel"
  additional_data = {
    unique_id = random_id.unique_id.hex
    node_id = "haproxy"
    auth_password = var.m3ahe_auth_password
    hostname = var.hostname
    domain = "example.com"
    configure_ssl = var.configure_ssl
    setup_haproxy = var.setup_haproxy
    cluster_size = var.cluster_size
    port = var.m3e_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_volume" "redis-volume" {
  count = var.add_data_volume ? var.cluster_size : 0
  instance_id = m3_instance.redis_sentinel[count.index].id
  name = "${var.instance_name}${count.index + 1}-data-volume-${random_id.unique_id.hex}"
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
  default     = "SMCC"
}
variable "OS_image" {
  description = "Instance OS image"
  default     = "Rocky9"
}
variable "shape" {
  description = "Instance shape"
  default     = "MEDIUM"
}
variable "key_name" {
  description = "SSH Key name"
}
variable "cluster_size" {
  description = "Number of Vault cluster nodes (minimum 3)"
  type        = number
  default     = 3

  validation {
    condition     = var.cluster_size >= 3
    error_message = "Cluster size must be 3 or greater for proper Redis HA operation."
  }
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
variable "m3ahe_auth_password" {
  description = "Password for the created Redis server replication auth"
  sensitive = "true"
}

variable "hostname" {
  description = "Hostname of instance"
  default     = "redis"
}
variable "configure_ssl" {
  description = "Enable SSL/TLS for Redis service"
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

variable "setup_haproxy" {
  description = "Enables load balancing node deployment"
  default     = false
}
variable "haproxy_shape" {
  description = "HAProxy instance shape"
  default     = "SMALL"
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
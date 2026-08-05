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
  sub_network = length(split(",", var.subnet_id)) > count.index ? split(",", var.subnet_id)[count.index] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  chef_profile = "redis_sentinel"
  additional_data = {
    groupIdentifier = var.instance_name
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = var.add_data_volume
    cluster_size = var.cluster_size
    unique_id = random_id.unique_id.hex
    node_id = tostring(count.index + 1)
    hostname = "${var.hostname}${count.index + 1}"
    domain = var.domain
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
  describe {
    public_ip  = false
    public_dns = false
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
  sub_network = var.haproxy_subnet_id != "" ? var.haproxy_subnet_id : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  chef_profile = "redis_sentinel"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = "10"
    unique_id = random_id.unique_id.hex
    node_id = "haproxy"
    auth_password = var.m3ahe_auth_password
    hostname = var.hostname
    domain = var.domain
    configure_ssl = var.configure_ssl
    setup_haproxy = var.setup_haproxy
    cluster_size = var.cluster_size
    port = var.m3e_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  describe {
    public_ip  = false
    public_dns = false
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
variable "cluster_size" {
  description = "Number of Vault cluster nodes (minimum 3)"
  type        = number
  default     = 3

  validation {
    condition     = var.cluster_size >= 3
    error_message = "Cluster size must be 3 or greater for proper Redis HA operation."
  }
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
variable "m3ahe_auth_password" {
  description = "Password for the created Redis server replication auth"
  sensitive = "true"
}

variable "hostname" {
  description = "Hostname of instance"
  default     = "redis"
}
variable "domain" {
  description = "Domain name for instance"
  default     = "service.example.com"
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
variable "haproxy_subnet_id" {
  description = "Subnet ID for the HAProxy instance. Defaults to the first subnet in subnet_id if empty."
  default     = ""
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
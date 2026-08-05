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

resource "m3_instance" "rabbitmq_instance" {
  count = var.cluster_size
  image = var.OS_image
  name = "${var.instance_name}${count.index + 1}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "rabbitmq_cluster"
  sub_network = length(split(",", var.subnet_id)) > count.index ? split(",", var.subnet_id)[count.index] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    groupIdentifier = var.instance_name
    "device_name" = "/dev/sda1"
    "volume_size" = var.root_volume_size
    node_id = tostring(count.index + 1)
    cluster_size = var.cluster_size
    unique_id = random_id.unique_id.hex
    add_data_volume = var.add_data_volume
    hostname = "${var.hostname}${count.index + 1}"
    domain = var.domain
    webui_domain = var.webui_domain
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    admin_name = var.m3e_admin_user_name
    admin_password = var.m3ahe_admin_user_password
    enable_backup = var.enable_backup
    backup_server = var.backup_server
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

resource "m3_instance" "rabbitmq_cluster_haproxy" {
  count = var.setup_haproxy ? 1 : 0
  image = var.OS_image
  name = "${var.instance_name}-haproxy"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.haproxy_shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "rabbitmq_cluster"
  sub_network = var.haproxy_subnet_id != "" ? var.haproxy_subnet_id : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = "10"
    unique_id = random_id.unique_id.hex
    node_id = "haproxy"
    hostname = var.hostname
    domain = var.domain
    webui_domain = var.webui_domain
    configure_ssl = var.configure_ssl
    setup_haproxy = var.setup_haproxy
    cluster_size = var.cluster_size
    
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_volume" "data-volume" {
  count = var.add_data_volume ? var.cluster_size : 0
  instance_id = m3_instance.rabbitmq_instance[count.index].id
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

  depends_on = [m3_instance.rabbitmq_instance]
}

variable "instance_name" {
  description = "Instance name"
  default     = "rabbitmqservice"
}
variable "OS_image" {
  description = "Instance OS image"
  default     = "Ubuntu22.04_64-bit"
}
variable "shape" {
  description = "Instance shape"
  default     = "MEDIUM" 
}
variable "key_name" {
  description = "key_name"
}
variable "cluster_size" {
  description = "Number of Vault cluster nodes (minimum 3)"
  type        = number
  default     = 3

  validation {
    condition     = var.cluster_size >= 3  && var.cluster_size % 2 == 1
    error_message = "Cluster size must be an odd number and at least 3 to ensure proper RabbitMQ HA operation."
  }
}
variable "subnet_id" {
  description = "SubnetID of instance"
  default     = "subnet-0164d58d072170dc2"
}
variable "haproxy_subnet_id" {
  description = "Subnet ID for the HAProxy instance. Defaults to the first subnet in subnet_id if empty."
  default     = ""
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
variable "m3e_admin_user_name" {
  description = "Created user with admin access"
  default     = "admin"
} 
variable "m3ahe_admin_user_password" {
  description = "Password for root login to the service"
  sensitive   = "true"
}
variable "hostname" {
  description = "Instance hostname"
  default     = "rabbitmq"
}
variable "configure_ssl" {
  description = "Enable SSL for service"
  default     = false
}
variable "domain" {
  description = "Domain name for instance"
  default     = "service.example.com"
}
variable "webui_domain" {
  description = "Public domain name for RabbitMQ"
  default     = "service.example.com"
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
  default     = true
}
variable "haproxy_shape" {
  description = "HAProxy instance shape"
  default     = "SMALL"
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
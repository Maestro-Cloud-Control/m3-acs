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

resource "m3_instance" "vault_instance" {
  count = var.cluster_size
  image = var.os_image
  name = "${var.instance_name}${count.index + 1}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "vault_cluster"
  sub_network = length(split(",", var.subnet_id)) > count.index ? split(",", var.subnet_id)[count.index] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    groupIdentifier = var.instance_name
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = "true"
    unique_id = random_id.unique_id.hex
    node_id = tostring(count.index + 1)
    vault_username = var.vault_username
    vault_user_password = var.m3ahe_vault_user_password
    api_port = var.vault_api_port
    cluster_port = var.vault_cluster_port
    hostname = "${var.hostname}${count.index + 1}"
    domain = var.domain
    configure_ssl = var.configure_ssl
    use_provided_cert = var.use_provided_cert
    provided_ca = var.provided_ca
    provided_fullchain = var.provided_fullchain
    provided_privkey = var.provided_privkey
    configure_pki = var.configure_pki
    domain_pki = var.domain_pki
    vault_service_name = var.vault_service_name
    enable_backup = var.enable_backup
    backup_server = var.backup_server
    enable_monitoring = var.enable_monitoring
    monitoring_server = var.monitoring_server
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
    Domain = "vault${count.index + 1}.${var.domain}"
  }
}

resource "m3_volume" "data-volume" {
  count = var.add_data_volume ? var.cluster_size : 0
  instance_id = m3_instance.vault_instance[count.index].id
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
  default     = "vaultclusternode"
}
variable "os_image" {
  description = "Instance OS image"
  default     = "Ubuntu22.04_64-bit"
}
variable "shape" {
  description = "Instance shape"
  default     = "XL2"
}
variable "key_name" {
  description = "Instance SSH key name"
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
variable "cluster_size" {
  description = "Number of Vault cluster nodes (minimum 3)"
  type        = number
  default     = 3

  validation {
    condition     = var.cluster_size >= 3
    error_message = "Cluster size must be 3 or greater for proper Vault HA operation."
  }
}

variable "vault_username" {
  description = "Vault admin username"
  default     = "admin"
}
variable "m3ahe_vault_user_password" {
  description = "Vault admin user password"
  sensitive   = true
}

variable "vault_api_port" {
  description = "Vault server API port"
  default     = "8200"
}
variable "vault_cluster_port" {
  description = "Vault cluster port for HA communication"
  default     = "8201"
}

variable "configure_ssl" {
  description = "Enable enhanced authentication mechanisms for created service user"
  default     = false
}
variable "hostname" {
  description = "Hostname of instance"
  default     = "vault"
}
variable "domain" {
  description = "Domain name for instance"
  default     = "service.example.com"
}

variable "use_provided_cert" {
  description = "Enable enhanced authentication mechanisms for created service user"
  default     = false
}
variable "provided_ca" {
  description = "Provided CA certificate (base64 encoded)"
  default     = "-"
  sensitive   = true
}
variable "provided_fullchain" {
  description = "Provided certificate (base64 encoded)"
  default     = "-"
  sensitive   = true
}
variable "provided_privkey" {
  description = "Provided private key (base64 encoded)"
  default     = "-"
  sensitive   = true
}

variable "configure_pki" {
  description = "Enable PKI engine"
  default     = false
}
variable "domain_pki" {
  description = "Domain name for instance"
  default     = "service.example.com"
}
variable "vault_service_name" {
  description = "Name of Vault certification server"
  default     = "mcc-vault-server"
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
  description = "Name of ELK monitoring server where new instance will be registered"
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
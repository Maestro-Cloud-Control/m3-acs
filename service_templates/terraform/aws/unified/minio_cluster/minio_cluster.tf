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

resource "m3_instance" "minio_cluster" {
  count = var.cluster_size
  image = var.OS_image
  name = "${var.instance_name}${count.index + 1}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "minio_cluster"
  sub_network = length(split(",", var.subnet_id)) > count.index ? split(",", var.subnet_id)[count.index] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    groupIdentifier = var.instance_name
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = "true"
    unique_id = random_id.unique_id.hex
    node_id = tostring(count.index + 1)
    hostname = "${var.hostname}${count.index + 1}"
    domain = var.domain
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name    
    minio_user_name = var.m3e_minio_user_name
    minio_user_password = var.m3ahe_minio_user_password
    minio_root_password = var.m3ah_minio_root_password
    api_port = var.m3e_api_port
    console_port = var.m3e_console_port
    configure_kes = var.configure_kes
    vault_endpoint = var.m3e_vault_endpoint
    vault_kv_name = var.m3e_vault_kv_name
    vault_kv_path = var.m3e_vault_kv_path
    vault_auth_role_id = var.m3e_vault_auth_role_id
    vault_auth_secret_id = var.m3e_vault_auth_secret_id
    cluster_size = var.cluster_size
    setup_haproxy = var.setup_haproxy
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

resource "m3_instance" "minio_cluster_haproxy" {
  count = var.setup_haproxy ? 1 : 0
  image = var.OS_image
  name = "${var.instance_name}-haproxy"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.haproxy_shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "minio_cluster"
  sub_network = var.haproxy_subnet_id != "" ? var.haproxy_subnet_id : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = "10"
    unique_id = random_id.unique_id.hex
    node_id = "haproxy"
    hostname = var.hostname
    domain = var.domain
    configure_ssl = var.configure_ssl
    api_port = var.m3e_api_port
    console_port = var.m3e_console_port
    setup_haproxy = var.setup_haproxy
    cluster_size = var.cluster_size
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_volume" "data_volume" {
  count = var.cluster_size
  instance_id = m3_instance.minio_cluster[count.index].id
  name = "${var.instance_name}${count.index}-data-volume-${random_id.unique_id.hex}"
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
  default     = "minioclusternode"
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
  description = "Comma-separated list of subnet IDs, one per cluster node (subnet1 or subnet1,subnet2,subnet3,subnet4)"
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
  default = "10"
}
variable "data_volume_size" {
  description = "Data volume size"
  default = "20"
}
variable "cluster_size" {
  description = "Number of MinIO cluster nodes (must be at least 4 for distributed mode)"
  type        = number
  default     = 4
  validation {
    condition     = var.cluster_size >= 4
    error_message = "MinIO distributed mode requires at least 4 nodes. cluster_size must be >= 4."
  }
}

variable "m3e_minio_user_name" {
  description = "Created user with admin access"
  default     = "admin"
}
variable "m3ah_minio_root_password" {
  description = "Password for login to the service"
  sensitive   = true
}
variable "m3ahe_minio_user_password" {
  description = "Password for login to the service"
  sensitive   = true
}
variable "m3e_api_port" {
  description = "MinIO server API port"
  default     = "9000"
}
variable "m3e_console_port" {
  description = "MinIO server WebUI port"
  default     = "9001"
}

variable "hostname" {
  description = "Hostname of instance"
  default     = "minio"
}
variable "domain" {
  description = "Domain name for instance"
  default     = "service.example.com"
}
variable "configure_ssl" {
  description = "Enable enhanced authentication mechanisms for created service user"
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

variable "configure_kes" {
  description = "Enable MinIO key encryption service (KES)"
  default     = false
}
variable "m3e_vault_endpoint" {
  description = "Vault endpoint for KES integration"
  default     = "http://vault.example.com:8200"
}

variable "m3e_vault_kv_name" {
  description = "Vault secrets engine name for KES integration"
  default     = "kv"
  sensitive   = true
}
variable "m3e_vault_kv_path" {
  description = "Vault secrets path  for KES integration"
  default     = ""
  sensitive   = true
}
variable "m3e_vault_auth_role_id" {
  description = "Vault AppRole RoleID for KES integration"
  default     = ""
  sensitive   = true
}
variable "m3e_vault_auth_secret_id" {
  description = "Vault AppRole SecretID for KES integration"
  default     = ""
  sensitive   = true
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
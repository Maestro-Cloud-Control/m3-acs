terraform {
  required_providers {
    m3 = {
      source = "Maestro-Cloud-Control/m3"
    }
  }
} 

provider "random" {}

resource "random_id" "unique_id" {
  byte_length = 8
}

provider "m3" {}

resource "m3_instance" "kafka_node_1" {
  image = var.OS_image
  name = "${var.instance_name}01"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "kafka_node"
  additional_data = {
    domain = "azin.local"
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    hostname = "${var.hostname}01"
    add_data_volume = var.add_data_volume
    node_id = "1"
    unique_id = random_id.unique_id.hex
    keystore_password = var.m3ah_keystore_password
    configure_schema_registry = var.configure_schema_registry
    enable_backup = var.enable_backup
    backup_server = var.backup_server
    enable_monitoring = var.enable_monitoring
    monitoring_server = var.monitoring_server
  }
}

resource "m3_instance" "kafka_node_2" {
  image = var.OS_image
  name = "${var.instance_name}02"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "kafka_node"
  additional_data = {
    domain = "azin.local"
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    hostname = "${var.hostname}02"
    add_data_volume = var.add_data_volume
    node_id = "2"
    unique_id = random_id.unique_id.hex
    keystore_password = var.m3ah_keystore_password
    configure_schema_registry = var.configure_schema_registry
    enable_backup = var.enable_backup
    backup_server = var.backup_server
    enable_monitoring = var.enable_monitoring
    monitoring_server = var.monitoring_server
  }
}

resource "m3_instance" "kafka_node_3" {
  image = var.OS_image
  name = "${var.instance_name}03"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "kafka_node"
  additional_data = {
    domain = "azin.local"
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    hostname = "${var.hostname}03"
    add_data_volume = var.add_data_volume
    node_id = "3"
    unique_id = random_id.unique_id.hex
    keystore_password = var.m3ah_keystore_password
    configure_schema_registry = var.configure_schema_registry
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

resource "m3_volume" "kafka-volume-1" {
  count = 1
  instance_id = m3_instance.kafka_node_1.id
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

resource "m3_volume" "kafka-volume-2" {
  count = 1
  instance_id = m3_instance.kafka_node_2.id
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

resource "m3_volume" "kafka-volume-3" {
  count = 1
  instance_id = m3_instance.kafka_node_3.id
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


variable "instance_name" {
  description = "Instance name prefix"
  default     = "kafkaclusternode"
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
  description = "SSH key name to apply to instance"
}
variable "add_data_volume" {
  description = "Additional data volume"
  default = true
}
variable "data_volume_size" {
  description = "Data volume size"
  default = "20"
}

variable "m3ah_keystore_password" {
  description = "Password for the keystore"
  sensitive = "true"
}

variable "hostname" {
  description = "Hostname of instance"
  default     = "kafka"
}
variable "use_pki_cert" {
  description = "Request certificate from Vault PKI server"
  default     = false
}
variable "vault_service_name" {
  description = "Name of Vault certification server"
  default     = "mcc-vault-server"
}

variable "configure_schema_registry" {
  description = "Configure Kafka Schema Registry"
  default     = true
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
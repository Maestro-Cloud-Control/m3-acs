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
  image = "Ubuntu22.04_64-bit"
  name = "${var.instance_name}01"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  chef_profile = "kafka_node"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    node_id = "1"
    unique_id = random_id.unique_id.hex
    keystore_password = var.m3ah_keystore_password
    configure_connect     = var.m3e_configure_connect
    connector_db_url      = var.m3e_connector_db_url
    connector_db_username = var.m3e_connector_db_username
    connector_db_password = var.m3_connector_db_password
    schema_registry_url   = var.m3e_schema_registry_url
    domain = var.domain
  }
}

resource "m3_instance" "kafka_node_2" {
  image = "Ubuntu22.04_64-bit"
  name = "${var.instance_name}02"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  chef_profile = "kafka_node"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    node_id = "2"
    unique_id = random_id.unique_id.hex
    keystore_password = var.m3ah_keystore_password
    configure_connect     = var.m3e_configure_connect
    connector_db_url      = var.m3e_connector_db_url
    connector_db_username = var.m3e_connector_db_username
    connector_db_password = var.m3_connector_db_password
    schema_registry_url   = var.m3e_schema_registry_url
    domain = var.domain
  }
}

resource "m3_instance" "kafka_node_3" {
  image = "Ubuntu22.04_64-bit"
  name = "${var.instance_name}03"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  sub_network = var.subnet_id
  security_groups = split(",", var.security_groups)
  chef_profile = "kafka_node"
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    node_id = "3"
    unique_id = random_id.unique_id.hex
    keystore_password = var.m3ah_keystore_password
    configure_connect     = var.m3e_configure_connect
    connector_db_url      = var.m3e_connector_db_url
    connector_db_username = var.m3e_connector_db_username
    connector_db_password = var.m3_connector_db_password
    schema_registry_url   = var.m3e_schema_registry_url
    domain = var.domain
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

variable "instance_name" {
  description = "Instance name prefix"
  default     = "kafkaclusternode"
}
variable "shape" {
  description = "Instance shape"
  default     = "XL2"
}
variable "key_name" {
  description = "m3_0_::) SSH key name to apply to instance"
}
variable "subnet_id" {
  description = "m3_2_::) SubnetID of instance"
  default     = "subnet-0164d58d072170dc2"
}
variable "security_groups" {
  description = "m3_3_::) Comma-separated list of security group IDs"
  default     = "sg-098f4950bf2e34dbe"
}
variable "root_volume_size" {
  description = "m3_1_::) Root volume size"
  default = "8"
}

variable "m3ah_keystore_password" {
  description = "Password for the keystore"
  sensitive = "true"
}

variable "domain" {
  description = "m3_4_::) Domain that will be used to generate certificates (kafkaN.<donaim>)"
  default     = "service.example.com"
}

variable "m3e_configure_connect" {
  description = "m3_5_::) Configure Kafka Connect and JDBC connector"
  default     = false
}
variable "m3e_connector_db_url" {
  description = "m3_6_::) PostgreSQL endpoint for JDBC Connector"
  default     = "postgres://postgres.example.com:5432"
}
variable "m3e_connector_db_username" {
  description = "m3_7_::) PostgreSQL username for JDBC Connector"
  sensitive   = true
}
variable "m3_connector_db_password" {
  description = "m3_8_::) PostgreSQL password for JDBC Connector"
  sensitive   = true
}
variable "m3e_schema_registry_url" {
  description = "m3_9_::) Schema Registry endpoint for JDBC Connector"
  default     = "https://schema-registry.example.com:8080"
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
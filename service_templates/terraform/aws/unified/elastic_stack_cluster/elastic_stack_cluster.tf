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

resource "m3_instance" "elastic_stack_instance" {
  count = var.cluster_size
  image = var.os_image
  name = "${var.instance_name}${count.index + 1}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "elastic_stack_cluster"
  sub_network = element(split(",", var.subnet_id), count.index % length(split(",", var.subnet_id)))
  security_groups = split(",", var.security_groups)
  additional_data = {
    groupIdentifier = var.instance_name
    "device_name" = "/dev/sda1"
    "volume_size" = var.root_volume_size
    add_data_volume = var.add_data_volume
    unique_id = random_id.unique_id.hex
    node_id = count.index + 1
    hostname = "${var.es_hostname}${count.index + 1}"
    domain = var.domain
    configure_ssl = "true"
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    configure_as_monitoring_service = var.configure_as_monitoring_service
    monitoring_server_name = var.monitoring_server_name
    elastic_super_password = var.m3ahe_elastic_super_password
    kibana_admin_password = var.m3ahe_kibana_admin_password
    kibana_viewer_password = var.m3ahe_kibana_viewer_password
    external_writer_password = var.m3ahe_external_writer_password
    beats_setup_password = var.m3ah_beats_setup_password
    beats_writer_password = var.m3ah_beats_writer_password
    logstash_internal_password = var.m3ah_logstash_internal_password
    cluster_size = var.cluster_size
    enable_backup = var.enable_backup
    snapshot_storage_uri = var.m3e_snapshot_storage_uri
    snapshot_storage_bucket = var.m3e_snapshot_storage_bucket
    snapshot_storage_access_key = var.m3e_snapshot_storage_access_key
    snapshot_storage_secret_key = var.m3e_snapshot_storage_secret_key
    enable_self_monitoring = var.enable_self_monitoring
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

resource "m3_instance" "kibana_instance" {
  image = var.os_image
  name = "${var.instance_name}-kibana"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.kibana_shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "elastic_stack_cluster"
  sub_network = var.kibana_subnet_id
  security_groups = split(",", var.security_groups)
  additional_data = {
    groupIdentifier = var.instance_name
    "device_name" = "/dev/sda1"
    "volume_size" = var.root_volume_size
    unique_id = random_id.unique_id.hex
    node_id = "kibana"
    hostname = var.kibana_hostname
    domain = var.domain
    kibana_domain = var.kibana_domain
    configure_ssl = "true"
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    cluster_size = var.cluster_size
    configure_as_monitoring_service = var.configure_as_monitoring_service
    enable_self_monitoring = var.enable_self_monitoring
    monitoring_server_name = var.monitoring_server_name
    service_agent_name = "${var.instance_name}-kibana"
    kibana_admin_password = var.m3ahe_kibana_admin_password
    beats_setup_password = var.m3ah_beats_setup_password
    beats_writer_password = var.m3ah_beats_writer_password
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

resource "m3_volume" "data-volume" {
  count = var.add_data_volume ? var.cluster_size : 0
  instance_id = m3_instance.elastic_stack_instance[count.index].id
  name = "${var.instance_name}${count.index + 1}-data-volume-${random_id.unique_id.hex}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  size_in_gb = var.data_volume_size
  additional_data = {
    "volume_type" = "gp3"
    "volume_iops" = "3000"
    "volume_throughput" = "150"
    "volume_size" = var.data_volume_size
  }
}

variable "instance_name" {
  description = "Instance name prefix"
  default     = "elasticclusternode"
}
variable "os_image" {
  description = "Instance OS image"
  default     = "Ubuntu22.04_64-bit"
}
variable "shape" {
  description = "Instance shape for Elasticsearch nodes"
  default     = "XL2"
}
variable "kibana_shape" {
  description = "Instance shape for Kibana node"
  default     = "MEDIUM"
}
variable "key_name" {
  description = "SSH key name"
}
variable "subnet_id" {
  description = "Comma-separated list of subnet IDs"
  default     = "subnet-0164d58d072170dc2"
}
variable "kibana_subnet_id" {
  description = "Subnet ID for Kibana"
  default     = "subnet-0164d58d072170dc2"
}
variable "security_groups" {
  description = "Comma-separated list of security group IDs"
  default     = "sg-098f4950bf2e34dbe"
}
variable "root_volume_size" {
  description = "Root volume size in GB"
  default     = "10"
}
variable "add_data_volume" {
  description = "Whether to add data volumes to ES nodes"
  default     = true
}
variable "data_volume_size" {
  description = "Data volume size in GB"
  default     = "20"
}
variable "cluster_size" {
  description = "Number of Elasticsearch nodes"
  default     = 3
  validation {
    condition     = var.cluster_size >= 2
    error_message = "Cluster size must be at least 2 for high availability."
  }
}

variable "es_hostname" {
  description = "Hostname of instance"
  default     = "es"
}
variable "kibana_hostname" {
  description = "Hostname of instance"
  default     = "kibana"
}
variable "domain" {
  description = "Domain for ES instances"
  default     = "service.example.com"
}
variable "kibana_domain" {
  description = "Domain for Kibana instances"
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

variable "configure_as_monitoring_service" {
  description = "Configure as monitoring service (creates beats_writer user and loads dashboards)"
  default     = false
}
variable "monitoring_server_name" {
  description = "Name of monitoring service (used when configure_as_monitoring_service=true)"
  default     = "mcc-monitoring-service"
}

variable "m3ahe_elastic_super_password" {
  description = "Password for 'elastic' superuser"
  sensitive   = true
}
variable "m3ahe_kibana_admin_password" {
  description = "Password for 'kibana_admin' admin user in WebUI"
  sensitive   = true
}
variable "m3ahe_kibana_viewer_password" {
  description = "Password for 'kibana_viewer' read-only user in WebUI"
  sensitive   = true
}
variable "m3ahe_external_writer_password" {
  description = "Password for 'external_writer' user for writing logs to Elasticsearch"
  sensitive   = true
}
variable "m3ah_beats_setup_password" {
  description = "Password for 'beats_setup' user for Beats setup (Filebeat/Metricbeat/Heartbeat/Auditbeat)"
  sensitive   = true
}
variable "m3ah_beats_writer_password" {
  description = "Password for 'beats_writer' user for Beats (Filebeat/Metricbeat/Heartbeat/Auditbeat)"
  sensitive   = true
}
variable "m3ah_logstash_internal_password" {
  description = "Password for 'logstash_internal' user for Logstash->Elasticsearch"
  sensitive   = true
}

variable "enable_backup" {
  description = "Enable S3-compatible snapshot repository"
  default     = true
}
variable "m3e_snapshot_storage_uri" {
  description = "Snapshot repository Storage URI (S3-compatible)"
  default     = "http://storage.example.com:9000"
}
variable "m3e_snapshot_storage_bucket" {
  description = "Snapshot repository Storage bucket name"
  default     = "elasticsearch-snapshot-repository"
}
variable "m3e_snapshot_storage_access_key" {
  description = "Snapshot repository Storage access key"
  sensitive   = true
}
variable "m3e_snapshot_storage_secret_key" {
  description = "Snapshot repository Storage secret key"
  sensitive   = true
}
variable "enable_self_monitoring" {
  description = "Enable self-monitoring with Metricbeat (only if configure_as_monitoring_service=true)"
  default     = false
}

variable "m3_tenantName" {
  description = "Tenant name"
}
variable "m3_regionName" {
  description = "Region name"
}
variable "m3_owner" {
  description = "Owner"
}
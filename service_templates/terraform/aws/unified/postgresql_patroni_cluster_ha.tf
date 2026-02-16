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

# ETCD Node 1
resource "m3_instance" "postgresql-etcd1" {
  image = var.OS_image
  name = "${var.instance_name}-etcd01"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_patroni_cluster_ha"
  sub_network = split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = "15"
    unique_id = random_id.unique_id.hex
    node_id = "etcd1"
    domain = var.domain
    configure_ssl = var.configure_ssl
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

# ETCD Node 2
resource "m3_instance" "postgresql-etcd2" {
  image = var.OS_image
  name = "${var.instance_name}-etcd02"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_patroni_cluster_ha"
  sub_network = length(split(",", var.subnet_id)) > 1 ? split(",", var.subnet_id)[1] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = "15"
    unique_id = random_id.unique_id.hex
    node_id = "etcd2"
    domain = var.domain
    configure_ssl = var.configure_ssl
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

# ETCD Node 3
resource "m3_instance" "postgresql-etcd3" {
  image = var.OS_image
  name = "${var.instance_name}-etcd03"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_patroni_cluster_ha"
  sub_network = length(split(",", var.subnet_id)) > 2 ? split(",", var.subnet_id)[2] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = "15"
    unique_id = random_id.unique_id.hex
    node_id = "etcd3"
    domain = var.domain
    configure_ssl = var.configure_ssl
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

# HAProxy Node 1
resource "m3_instance" "postgresql-haproxy1" {
  image = var.OS_image
  name = "${var.instance_name}-haproxy01"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_patroni_cluster_ha"
  sub_network = split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = "15"
    unique_id = random_id.unique_id.hex
    node_id = "haproxy1"
    domain = var.domain
    configure_ssl = var.configure_ssl
    postgresql_port = var.m3e_service_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

# HAProxy Node 2
resource "m3_instance" "postgresql-haproxy2" {
  image = var.OS_image
  name = "${var.instance_name}-haproxy02"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_patroni_cluster_ha"
  sub_network = length(split(",", var.subnet_id)) > 1 ? split(",", var.subnet_id)[1] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = "15"
    unique_id = random_id.unique_id.hex
    node_id = "haproxy2"
    domain = var.domain
    configure_ssl = var.configure_ssl
    postgresql_port = var.m3e_service_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

# PostgreSQL Node 1
resource "m3_instance" "postgresql-node1" {
  image = var.OS_image
  name = "${var.instance_name}01"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_patroni_cluster_ha"
  sub_network = split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = var.add_data_volume
    unique_id = random_id.unique_id.hex
    node_id = "psql1"
    domain = var.domain
    configure_ssl = var.configure_ssl
    replication_password = var.m3ah_replication_password
    admin_user_name = var.m3e_admin_user_name
    admin_user_password = var.m3ahe_admin_user_password
    database_name = var.m3e_database_name
    postgresql_port = var.m3e_service_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
}

# PostgreSQL Node 2
resource "m3_instance" "postgresql-node2" {
  image = var.OS_image
  name = "${var.instance_name}02"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_patroni_cluster_ha"
  sub_network = length(split(",", var.subnet_id)) > 1 ? split(",", var.subnet_id)[1] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = var.add_data_volume
    unique_id = random_id.unique_id.hex
    node_id = "psql2"
    domain = var.domain
    configure_ssl = var.configure_ssl
    replication_password = var.m3ah_replication_password
    admin_user_name = var.m3e_admin_user_name
    admin_user_password = var.m3ahe_admin_user_password
    database_name = var.m3e_database_name
    postgresql_port = var.m3e_service_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.postgresql-node1]
}

# PostgreSQL Node 3
resource "m3_instance" "postgresql-node3" {
  image = var.OS_image
  name = "${var.instance_name}03"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  shape = var.shape
  enable_chef = true
  key = var.key_name
  owner = var.m3_owner
  chef_profile = "postgresql_patroni_cluster_ha"
  sub_network = length(split(",", var.subnet_id)) > 2 ? split(",", var.subnet_id)[2] : split(",", var.subnet_id)[0]
  security_groups = split(",", var.security_groups)
  additional_data = {
    "device_name" = "/dev/sda1"
    "volume_size"  = var.root_volume_size
    add_data_volume = var.add_data_volume
    unique_id = random_id.unique_id.hex
    node_id = "psql3"
    domain = var.domain
    configure_ssl = var.configure_ssl
    replication_password = var.m3ah_replication_password
    admin_user_name = var.m3e_admin_user_name
    admin_user_password = var.m3ahe_admin_user_password
    database_name = var.m3e_database_name
    postgresql_port = var.m3e_service_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.postgresql-node1]
}

resource "m3_volume" "data-volume-01" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.postgresql-node1.id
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

resource "m3_volume" "wal-volume-01" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.postgresql-node1.id
  name = "${var.instance_name}01-wal-volume-${random_id.unique_id.hex}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  size_in_gb = var.wal_volume_size
  additional_data = {
    "volume_type" = "gp3"
    "volume_iops"  = "3000"
    "volume_throughput" = "150"
    "volume_size" = var.wal_volume_size
  }
  depends_on = [m3_volume.data-volume-01]
}

resource "m3_volume" "data-volume-02" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.postgresql-node2.id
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

resource "m3_volume" "wal-volume-02" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.postgresql-node2.id
  name = "${var.instance_name}02-wal-volume-${random_id.unique_id.hex}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  size_in_gb = var.wal_volume_size
  additional_data = {
    "volume_type" = "gp3"
    "volume_iops"  = "3000"
    "volume_throughput" = "150"
    "volume_size" = var.wal_volume_size
  }
  depends_on = [m3_volume.data-volume-02]
}

resource "m3_volume" "data-volume-03" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.postgresql-node3.id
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

resource "m3_volume" "wal-volume-03" {
  count = var.add_data_volume ? 1 : 0
  instance_id = m3_instance.postgresql-node3.id
  name = "${var.instance_name}03-wal-volume-${random_id.unique_id.hex}"
  region = var.m3_regionName
  tenant = var.m3_tenantName
  size_in_gb = var.wal_volume_size
  additional_data = {
    "volume_type" = "gp3"
    "volume_iops"  = "3000"
    "volume_throughput" = "150"
    "volume_size" = var.wal_volume_size
  }
  depends_on = [m3_volume.data-volume-03]
}

# Variables

variable "instance_name" {
  description = "Instance name prefix"
  default     = "postgresql-ha-node"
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
  description = "SSH key name to apply to instance"
}
variable "subnet_id" {
  description = "Comma-separated list of subnet IDs (subnet1 or subnet1,subnet2,subnet3)"
  default     = "subnet-0164d58d072170dc2"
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
variable "wal_volume_size" {
  description = "Data volume size"
  default = "20"
}

variable "configure_ssl" {
  description = "Enable SSL/TLS configuration for PostgreSQL"
  default     = true
}
variable "domain" {
  description = "Domain that will be used to generate certificates (kafkaN.<domain>)"
  default     = "service.example.com"
}

variable "m3e_admin_user_name" {
  description = "PostgreSQL admin user name"
  default     = "admin"
  type        = string
}
variable "m3ahe_admin_user_password" {
  description = "PostgreSQL admin user password"
  sensitive   = true
}
variable "m3e_database_name" {
  description = "PostgreSQL database name"
  default     = "admin_db"
  type        = string
}
variable "m3e_service_port" {
  description = "Port for PostgreSQL service"
  default     = "5432"
}
variable "m3ah_replication_password" {
  description = "PostgreSQL replication user password (autogenerated)"
  sensitive   = true
}

variable "m3_regionName" {
  description = "Region name"
  type        = string
}
variable "m3_tenantName" {
  description = "Tenant name"
  type        = string
}
variable "m3_owner" {
  description = "Owner"
  type        = string
}
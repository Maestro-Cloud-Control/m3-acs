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
  additional_data = {
    groupIdentifier = var.instance_name
    unique_id = random_id.unique_id.hex
    node_id = "etcd1"
    hostname = "${var.etcd_hostname}1"
    domain = "azin.local"
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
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
  additional_data = {
    groupIdentifier = var.instance_name
    unique_id = random_id.unique_id.hex
    node_id = "etcd2"
    hostname = "${var.etcd_hostname}2"
    domain = "azin.local"
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.postgresql-etcd1]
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
  additional_data = {
    groupIdentifier = var.instance_name
    unique_id = random_id.unique_id.hex
    node_id = "etcd3"
    hostname = "${var.etcd_hostname}3"
    domain = "azin.local"
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.postgresql-etcd2]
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
  additional_data = {
    groupIdentifier = var.instance_name
    unique_id = random_id.unique_id.hex
    node_id = "haproxy1"
    hostname = "${var.haproxy_hostname}1"
    domain = "azin.local"
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    postgresql_port = var.m3e_service_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.postgresql-etcd3]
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
  additional_data = {
    groupIdentifier = var.instance_name
    unique_id = random_id.unique_id.hex
    node_id = "haproxy2"
    hostname = "${var.haproxy_hostname}2"
    domain = "azin.local"
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
    postgresql_port = var.m3e_service_port
  }
  tags = {
    DeploymentType = "mcc-platform-service"
    Environment = "mcc"
  }
  depends_on = [m3_instance.postgresql-haproxy1]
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
  additional_data = {
    add_data_volume = var.add_data_volume
    groupIdentifier = var.instance_name
    unique_id = random_id.unique_id.hex
    node_id = "psql1"
    hostname = "${var.psql_hostname}1"
    domain = "azin.local"
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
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
  depends_on = [m3_instance.postgresql-haproxy2]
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
  additional_data = {
    add_data_volume = var.add_data_volume
    groupIdentifier = var.instance_name
    unique_id = random_id.unique_id.hex
    node_id = "psql2"
    hostname = "${var.psql_hostname}2"
    domain = "azin.local"
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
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
  additional_data = {
    add_data_volume = var.add_data_volume
    groupIdentifier = var.instance_name
    unique_id = random_id.unique_id.hex
    node_id = "psql3"
    hostname = "${var.psql_hostname}3"
    domain = "azin.local"
    configure_ssl = var.configure_ssl
    use_pki_cert = var.use_pki_cert
    vault_service_name = var.vault_service_name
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
  depends_on = [m3_instance.postgresql-node2]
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
}

# Variables

variable "instance_name" {
  description = "Instance name prefix"
  default     = "postgresqlha"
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
variable "wal_volume_size" {
  description = "Data volume size"
  default = "20"
}

variable "configure_ssl" {
  description = "Enable SSL/TLS configuration for PostgreSQL"
  default     = true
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

variable "use_pki_cert" {
  description = "Request certificate from Vault PKI server"
  default     = false
}
variable "vault_service_name" {
  description = "Name of Vault certification server"
  default     = "mcc-vault-server"
}

variable "etcd_hostname" {
  description = "Hostname of instance"
  default     = "etcd"
}
variable "haproxy_hostname" {
  description = "Hostname of instance"
  default     = "postgresql"
}
variable "psql_hostname" {
  description = "Hostname of instance"
  default     = "psql"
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
# Name: Kafka Cluster

## Short description:
### Distributed event streaming platform cluster

## Description:
### Kafka is an open-source distributed event streaming platform designed for high-throughput, fault-tolerant, and scalable data pipelines. It is widely used for messaging, stream processing, event sourcing, and log aggregation in modern applications. Kafka's architecture uses topics to organize and distribute data, with producers pushing events and consumers processing them in real time. Its durability, scalability, and support for event streaming make it a core component for handling massive amounts of data in systems requiring real-time analytics and event processing.
# Supported OS images:
```
Ubuntu22.04_64-bit
RHEL8_64-bit
RHEL9_64-bit
```

## Instructions:
### When creating PaaS:
1. You have to specify domain name, ex. `domain.com`
2. When PaaS will be deployed, certificate for `kafka1.domain.com`, `kafka2.domain.com`, `kafka3.domain.com` will be generated and shared through nodes.
3. If you want to configure Kafka Connect and JDBC connector you can enable `configure_connect` and provide required params, then connector will be created.
### After the Kafka PaaS service is created:
1. Use the provided public IPv4 address or public DNS name to connect to the Kafka cluster.
2. By default, Kafka clients communicate on port `9092`.
3. Executables located in `/opt/kafka/bin/`.
4. To connect using SSL (preconfigured method), use flag `--command-config /opt/kafka/ssl/client.properties`

While starting service, in setup wizard following parameters are available:
- key_name: Your SSH key name. You can add it in 'Management' tab.
- root_volume_size: Size of instance root volume, in GB. Example: '25' - 25 GB.
- subnet_id: Subnet ID where instance will be deployed.
- security_groups: List of security group IDs, separated by comma. Example: 'sg-123abc,sg-456def'.
- domain: Domain that will be included to CN of self-signed certificates.

- m3e_configure_connect: Enable Kafka Connect configuration.
- m3e_connector_db_url: Database URL for the JDBC connector.
- m3e_connector_db_username: Database username for the JDBC connector.
- m3e_connector_db_password: Database password for the JDBC connector.
- m3e_schema_registry_url: URL for the schema registry service.

# Name: RabbitMQ

## Short description:
### Highly available RabbitMQ cluster with multiple nodes for resilient message delivery and fault tolerance

## Description:

### RabbitMQ Cluster is a high-availability message broker deployment that consists of multiple RabbitMQ nodes working together. Queues, exchanges, bindings, and users are managed centrally across the cluster, while mirrored or quorum queue strategies help maintain service continuity during node failures. This architecture provides reliable asynchronous messaging, improved resilience, and operational flexibility for production workloads.

# Supported OS images:
```
Ubuntu22.04_64-bit
RHEL8_64-bit
RHEL9_64-bit
```

## Instructions:
### After the RabbitMQ PaaS service is created:
1. Use the provided public IPv4 address or public DNS name of a RabbitMQ node.
2. Connect applications using AMQP with the provided RabbitMQ username and password.
3. If the management plugin is enabled, open the management UI at http://<public-ip-or-dns>:15672 and sign in with the provided credentials.
4. Validate connectivity from a client host, for example by testing AMQP access on port 5672.

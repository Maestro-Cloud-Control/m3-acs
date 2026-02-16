# Name: Kafka

## Short description:
### Distributed event streaming platform for building real-time data pipelines and applications

## Description:
### Kafka is an open-source distributed event streaming platform designed for high-throughput, fault-tolerant, and scalable data pipelines. It is widely used for messaging, stream processing, event sourcing, and log aggregation in modern applications. Kafka's architecture uses topics to organize and distribute data, with producers pushing events and consumers processing them in real time. Its durability, scalability, and support for event streaming make it a core component for handling massive amounts of data in systems requiring real-time analytics and event processing.
# Supported OS images:
```
Ubuntu22.04_64-bit
RHEL8_64-bit
RHEL9_64-bit
```

## Instructions:
### After the Kafka PaaS service is created:
1. Use the provided public IPv4 address or public DNS name to connect to the Kafka cluster.
2. By default, Kafka clients communicate on port `9092`.

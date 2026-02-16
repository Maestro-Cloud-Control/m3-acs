# Name: MongoDB

## Short description:
### Highly available MongoDB cluster with three replica set members for redundancy and fault tolerance

## Description:

### MongoDB Replica Set is a high-availability MongoDB deployment consisting of three nodes: one primary and two secondary members. Data is synchronously replicated from the primary to the secondaries, ensuring durability and automatic failover in case of node failure. The replica set provides built-in redundancy, automatic leader election, and read scalability through secondary nodes. This architecture is suitable for production workloads that require high availability, data consistency, and resilience against infrastructure failures.
# Supported OS images:
```
Ubuntu22.04_64-bit
RHEL8_64-bit
RHEL9_64-bit
```

## Instructions:
### After the MongoDB PaaS service is created:
1. Use the provided public IPv4 address or public DNS name to connect to the MongoDB cluster.
2. Depending on the setup, you may need to authenticate using the MongoDB password (sent to your email or provided via the service dashboard):
3. Use `mongosh` with provided credentials to connect.

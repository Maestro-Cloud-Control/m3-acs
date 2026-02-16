# Name: Redis Sentinel Cluster

## Short description:
### High-performance, in-memory data store cluster used as a database, cache, and message broker

## Description:
### Redis is an open-source, in-memory key-value store known for its exceptional speed and performance. Its versatility allows it to be used as a database, a distributed cache, or a message broker in applications requiring low-latency responses. Redis supports various data structures, including strings, hashes, lists, sets, and sorted sets, offering developers flexible solutions for their needs. With features like pub/sub messaging, Lua scripting, persistence, and replication, Redis is widely adopted for diverse use cases such as caching, real-time analytics, and session management.
# Supported OS images:
```
Ubuntu22.04_64-bit
RHEL8_64-bit
RHEL9_64-bit
```

## Instructions:
### After the Redis PaaS service is created:
1. Use the provided public IPv4 address or public DNS name to connect to the any Redis instance in cluster.
2. Depending on the setup, you may need to authenticate using the Redis password (sent to your email or provided via the service dashboard):
3. Use `redis-cli` with provided credentials to connect.

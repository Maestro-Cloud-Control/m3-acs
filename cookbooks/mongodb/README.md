# Name: MongoDB / Percona Server for MongoDB

## Short description:
### NoSQL document database that stores data in JSON-like documents instead of traditional tables. Supports both MongoDB Community Edition and Percona Server for MongoDB.

## Description:

### MongoDB is an open-source, document-oriented database that stores data in flexible, JSON-like documents, allowing dynamic schemas and easy mapping to application objects. It is designed for distributed environments, offering built-in high availability, horizontal scaling, replication, and sharding. MongoDB is widely used for real-time analytics, content management, and applications requiring flexible, scalable, and reliable data storage.
# Supported OS images:
```
Ubuntu22.04_64-bit
RHEL8_64-bit
RHEL9_64-bit
```

## Instructions:
### After the MongoDB PaaS service is created:
1. Use the provided public IPv4 address or public DNS name to connect to the MongoDB instance.
2. Depending on the setup, you may need to authenticate using the MongoDB password (sent to your email or provided via the service dashboard):
3. Use `mongosh` with provided credentials to connect.

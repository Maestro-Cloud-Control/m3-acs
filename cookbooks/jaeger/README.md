# Name: Jaeger

## Short description:
### Open-source distributed tracing system for monitoring and troubleshooting microservices

## Description:
### Jaeger provides end-to-end distributed tracing capabilities, enabling developers to monitor and troubleshoot complex microservices architectures. It offers performance monitoring, dependency analysis, and root cause analysis through comprehensive trace collection and visualization. With support for multiple storage backends including memory and Elasticsearch, Jaeger scales efficiently across different deployment scenarios. The system features a modern web UI for trace exploration, service dependency graphs, and performance metrics analysis. Jaeger integrates seamlessly with OpenTelemetry and various application frameworks, making it suitable for both development and production environments.

## Instructions:
### 
After the PaaS service is created, you can use the public IPv4 address or public DNS name provided by the PaaS to access the Jaeger UI. The service provides a web interface for distributed tracing analysis and monitoring.
Use the WebUI port specified in the wizard to connect to the Jaeger Query interface for trace exploration and analysis.
If you choose the `configure ssl` option - Jaeger will be configured to use self-signed certificates (automatically generated) with nginx as a reverse proxy. Basic authentication will be enabled using the provided username and password.
If you provided a domain in the setup wizard, the self-generated certificate will include this domain in the certificate's Common Name for proper SSL validation.

While starting service, in setup wizard following parameters are available:
- key_name: Your SSH key name. You can add it in 'Management' tab.
- root_volume_size: Size of instance root volume, in GB. Example: '25' - 25 GB. Default: '8'.
- subnet_id: Subnet ID where instance will be deployed.
- security_groups: List of security group IDs, separated by comma. Example: 'sg-123abc,sg-456def'.

- configure_ssl: Option to configure server to work in SSL mode with nginx reverse proxy (SSL certificates will be auto-generated). If true - UI available via https, else - http. Requires domain specification in field below. Default: false.
- domain: Domain name for instance that will be included in the CN of self-signed certificates. Default: 'service.example.com'.

- m3e_query_port: The port on which the Jaeger Query service will listen for connections. Default: '16686'

- m3e_elasticsearch_url: Elasticsearch server URL for persistent storage (e.g., 'http://elasticsearch:9200'). Leave empty to use in-memory storage. Keep '-' if not set URL implicitly.

For Elasticsearch integration, ensure your Elasticsearch cluster is accessible and has sufficient resources for trace data storage. The Elasticsearch user should have permissions to create and manage indices with the specified prefix.

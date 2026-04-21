# Name: Kiali

## Short description:
### Kiali is a tool for observing, managing, and analyzing the Istio service mesh architecture.

## Description:

### Kiali provides a graphical interface for monitoring services, tracing requests, viewing metrics, and visualizing the mesh topology. It helps you quickly identify issues, analyze traffic, and optimize service performance within Istio.

### 
# Supported OS images:
```
Ubuntu22.04_64-bit
RHEL8_64-bit
RHEL9_64-bit
```

## Instructions:
Before deployment, ensure the following:
1. Kiali RBAC is enabled in your cluster’s addons list.
2. Prometheus OpenCollector is enabled in cluster.
3. Create token for Kiali service account
3. ServiceMonitor resources are enabled for all services used by Istio to enable Prometheus metric collection.
4. Provide cluster name, cluster server address, SA token and certificate-authority-data if needed when deploying Kiali via this chef cookbook.

After deployment, you can access kiali http://domain_name:20001/kiali


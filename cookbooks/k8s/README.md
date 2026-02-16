# Name: Kubernetes Cluster

## Short description:
### Container orchestration platform for automating deployment, scaling, and management of containerized applications.

## Description:
### Kubernetes (k8s) is an open-source platform designed to automate the deployment, scaling, and management of containerized workloads and services. It provides a robust architecture for orchestrating containerized applications across clusters of machines, ensuring high availability and efficient resource utilization. Kubernetes organizes containers into logical units known as pods, groups them using services, and allows for powerful scaling and networking capabilities to adapt to demand. With its rich ecosystem and integration with major cloud providers, Kubernetes has become the de facto standard for managing cloud-native applications and microservices architectures.

## Instructions:
### After the PaaS service is created, you can use the public IPv4 address or public DNS name provided by the PaaS to connect to any k8s node. To check cluster status login to `master` instance and use following command: `/var/lib/rancher/rke2/bin/kubectl get nodes`.

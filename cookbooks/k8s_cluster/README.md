# Name: Kubernetes Cluster (RKE2)

## Short description:
### Kubernetes distribution with enhanced security and simplified operations for enterprise workloads.

## Description:
### RKE2 (Rancher Kubernetes Engine 2) is a fully conformant, production-grade Kubernetes distribution that combines the best of RKE1 and K3s. It provides a secure, stable, and easy-to-manage Kubernetes platform designed for running containerized applications at scale. RKE2 features embedded etcd for cluster state management, built-in containerd runtime, and automatic certificate rotation. The platform supports high-availability configurations with multiple server nodes, automatic load balancing, and seamless scaling of worker nodes. With its focus on security and compliance (CIS hardening), RKE2 is ideal for regulated industries and production environments requiring robust container orchestration.

## Instructions:
### After deployment, connect to any server node using the provided public IPv4 address or DNS name. The cluster consists of server nodes (control plane) and optional worker nodes. To verify cluster status, SSH to a server node and run: `/var/lib/rancher/rke2/bin/kubectl get nodes`. The kubeconfig file is located at `/etc/rancher/rke2/rke2.yaml`. For external access, copy this file and update the server address to the HAProxy load balancer endpoint (if deployed) or a server node's public IP.

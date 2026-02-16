#!/bin/bash
set -euo pipefail

# Variables
KUBECTL="sudo /var/lib/rancher/rke2/bin/kubectl --kubeconfig /etc/rancher/rke2/rke2.yaml"
TEST_NS="k8s-health-check-$(date +%s)"
DNS_IMAGE="${DNS_IMAGE:-gcr.io/kubernetes-e2e-test-images/dnsutils:1.3}"

# Results array for summary
declare -A RESULTS

# Cleanup
cleanup() {
  echo "=== Cleaning up test namespace ==="
  $KUBECTL delete ns "$TEST_NS" --ignore-not-found >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "=== 0. Creating test namespace: $TEST_NS ==="
$KUBECTL create ns "$TEST_NS"

### 1. Node status
echo -e "\n=== 1. Checking node status ==="
if $KUBECTL get nodes -o wide; then
  RESULTS["Nodes"]="✅"
else
  RESULTS["Nodes"]="❌"
fi

### 2. Cluster health
echo -e "\n=== 2. Checking cluster health ==="
READYZ_OUTPUT=$($KUBECTL get --raw='/readyz?verbose' | sed 's/ok/✅/g; s/fail/❌/g')
echo "$READYZ_OUTPUT"
if grep -q "❌" <<< "$READYZ_OUTPUT"; then
  RESULTS["ClusterHealth"]="⚠️"
else
  RESULTS["ClusterHealth"]="✅"
fi

### 3. Deploy nginx pod
echo -e "\n=== 3. Deploying nginx pod ==="
if $KUBECTL run nginx --image=nginx --restart=Never -n "$TEST_NS" && \
   $KUBECTL wait --for=condition=Ready pod/nginx -n "$TEST_NS" --timeout=60s; then
  $KUBECTL get pods -o wide -n "$TEST_NS"
  RESULTS["NginxDeploy"]="✅"
else
  RESULTS["NginxDeploy"]="❌"
fi

### 4. Expose nginx
echo -e "\n=== 4. Exposing nginx via NodePort ==="
if $KUBECTL expose pod nginx --port=80 --type=NodePort -n "$TEST_NS"; then
  NODEPORT=$($KUBECTL get svc nginx -n "$TEST_NS" -o jsonpath='{.spec.ports[0].nodePort}')
  NODEIP=$($KUBECTL get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
  echo "Try: curl http://$NODEIP:$NODEPORT"
  RESULTS["ExposeNginx"]="✅"
else
  RESULTS["ExposeNginx"]="❌"
fi

### 5. Scale nginx
echo -e "\n=== 5. Scaling nginx to 3 replicas ==="
$KUBECTL delete pod nginx -n "$TEST_NS" --ignore-not-found
if $KUBECTL create deployment nginx --image=nginx -n "$TEST_NS" && \
   $KUBECTL scale deployment nginx --replicas=3 -n "$TEST_NS" && \
   $KUBECTL rollout status deployment/nginx -n "$TEST_NS" --timeout=60s; then
  $KUBECTL get pods -o wide -n "$TEST_NS"
  RESULTS["ScaleNginx"]="✅"
else
  RESULTS["ScaleNginx"]="❌"
fi

### 6. Pod distribution
echo -e "\n=== 6. Checking pod distribution across nodes ==="
NODE_COUNT=$($KUBECTL get nodes --no-headers | wc -l)
if (( NODE_COUNT > 1 )); then
  POD_NODES=$($KUBECTL get pods -o wide -n "$TEST_NS" | awk 'NR>1 {print $7}' | sort -u | wc -l)
  echo "Pods are on $POD_NODES distinct nodes"
  if (( POD_NODES > 1 )); then
    RESULTS["PodSpread"]="✅"
  else
    RESULTS["PodSpread"]="❌"
  fi
else
  echo "Single-node cluster — skipping distribution check"
  RESULTS["PodSpread"]="N/A"
fi

### 7. DNS tests
echo -e "\n=== 7. Testing DNS in dnsutils pod ==="
echo "Using image: $DNS_IMAGE"
$KUBECTL run dns-test --image="$DNS_IMAGE" --restart=Never -n "$TEST_NS" -- sleep 3600
$KUBECTL wait --for=condition=Ready pod/dns-test -n "$TEST_NS" --timeout=120s

# Internal DNS check
echo "--- Internal DNS check (kubernetes.default.svc.cluster.local) ---"
if $KUBECTL exec dns-test -n "$TEST_NS" -- nslookup kubernetes.default; then
  RESULTS["DNSInternal"]="✅"
else
  RESULTS["DNSInternal"]="❌"
fi

# External DNS check
echo "--- External DNS check (example.com) ---"
if $KUBECTL exec dns-test -n "$TEST_NS" -- nslookup example.com; then
  RESULTS["DNSExternal"]="✅"
else
  RESULTS["DNSExternal"]="❌"
fi

### Final summary
echo -e "\n=== Summary ==="
for test in Nodes ClusterHealth NginxDeploy ExposeNginx ScaleNginx PodSpread DNSInternal DNSExternal; do
  printf "%-15s %s\n" "$test" "${RESULTS[$test]:-❓}"
done

echo -e "\nHealth check completed."

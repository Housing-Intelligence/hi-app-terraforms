#!/bin/bash

set -euo pipefail

source /etc/kubernetes/bootstrap.env

LOG_FILE=/var/log/k8s-control-plane-bootstrap.log

exec > >(tee -a "$LOG_FILE") 2>&1

echo "====================================="
echo "[INFO] Control Plane bootstrap start"
echo "====================================="

# Prepare the node
/usr/local/sbin/prepare-node.sh

# Wait for containerd
until systemctl is-active --quiet containerd; do
    echo "[INFO] Waiting for containerd..."
    sleep 5
done

# Get private IP using IMDSv2
TOKEN=$(curl -fsS -X PUT \
    "http://169.254.169.254/latest/api/token" \
    -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")

PRIVATE_IP=$(curl -fsS \
    -H "X-aws-ec2-metadata-token: $TOKEN" \
    http://169.254.169.254/latest/meta-data/local-ipv4)

echo "[INFO] Control Plane private IP: $PRIVATE_IP"

# Initialize Kubernetes only once
if [ ! -f /etc/kubernetes/admin.conf ]; then

    echo "[INFO] Running kubeadm init..."

    kubeadm init \
        --apiserver-advertise-address="$PRIVATE_IP" \
        --pod-network-cidr="$POD_CIDR" \
        --node-name="$CLUSTER_ID" \
        --cri-socket="$CRI_SOCKET"

else
    echo "[INFO] Kubernetes already initialized."
fi

# Configure kubectl for root
mkdir -p /root/.kube

cp -f /etc/kubernetes/admin.conf /root/.kube/config

chmod 600 /root/.kube/config

export KUBECONFIG=/etc/kubernetes/admin.conf

# Wait for API Server
echo "[INFO] Waiting for Kubernetes API..."

until kubectl get nodes >/dev/null 2>&1; do
    sleep 5
done

# Install Calico CNI
echo "[INFO] Applying Calico CNI..."

sed "s|192\\.168\\.0\\.0/16|${POD_CIDR}|g" "$CALICO_MANIFEST_PATH" |
    kubectl apply -f -

# Wait for Calico
echo "[INFO] Waiting for Calico..."

kubectl rollout status daemonset/calico-node \
    -n kube-system \
    --timeout=600s

# Generate Worker Join Command
echo "[INFO] Generating Worker Join Command..."

JOIN_COMMAND=$(kubeadm token create \
    --ttl 24h \
    --print-join-command)

# Store Join Command securely in SSM Parameter Store
echo "[INFO] Publishing Join Command to SSM..."

aws ssm put-parameter \
    --region "$AWS_REGION" \
    --name "$JOIN_PARAMETER_NAME" \
    --type SecureString \
    --value "$JOIN_COMMAND" \
    --tier Standard \
    --overwrite

echo "[INFO] Join Command published successfully."

# Wait for the first worker to register, then label it for Redis storage.
echo "[INFO] Waiting for the first worker node to register..."

REDIS_STORAGE_NODE=""
for attempt in $(seq 1 180); do
    WORKER_NODE=$(kubectl get nodes \
        --selector='!node-role.kubernetes.io/control-plane' \
        --sort-by=.metadata.creationTimestamp \
        -o name 2>/dev/null | head -n 1 || true)

    if [[ -n "$WORKER_NODE" ]]; then
        REDIS_STORAGE_NODE="${WORKER_NODE#node/}"
        break
    fi

    echo "[INFO] No worker node registered yet (attempt ${attempt}/180)."
    sleep 10
done

if [[ -z "$REDIS_STORAGE_NODE" ]]; then
    echo "[ERROR] No worker node registered within 30 minutes."
    exit 1
fi

echo "[INFO] Labeling first registered worker ${REDIS_STORAGE_NODE} for Redis storage..."
kubectl label node "$REDIS_STORAGE_NODE" redis-storage=true --overwrite

# Load manifests from the configured S3 path. This script can also be rerun
# independently with: sudo /usr/local/sbin/load-kube-manifest.sh
echo "[INFO] Applying Kubernetes manifests..."
/usr/local/sbin/load-kube-manifest.sh

echo "====================================="
echo "[INFO] Control Plane bootstrap completed"
echo "====================================="
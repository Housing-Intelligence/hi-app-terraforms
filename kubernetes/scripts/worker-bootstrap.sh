#!/bin/bash

set -euo pipefail

source /etc/kubernetes/bootstrap.env

LOG_FILE=/var/log/k8s-worker-bootstrap.log

exec > >(tee -a "$LOG_FILE") 2>&1

echo "====================================="
echo "[INFO] Worker bootstrap start"
echo "====================================="

# Prepare the node
/usr/local/sbin/prepare-node.sh

# Wait for containerd
until systemctl is-active --quiet containerd; do
    echo "[INFO] Waiting for containerd..."
    sleep 5
done


REDIS_DATA_DIR="/mnt/redis-data"

mkdir -p "$REDIS_DATA_DIR"

chown 999:999 "$REDIS_DATA_DIR"
chmod 700 "$REDIS_DATA_DIR"

echo "Redis data directory prepared."

# Already joined?
JOINED_MARKER="/var/lib/kubernetes/worker-joined"

if [ -f "$JOINED_MARKER" ]; then
    echo "[INFO] Worker already joined the cluster."
    exit 0
fi

if [ -f /etc/kubernetes/kubelet.conf ]; then
    echo "[WARN] Found incomplete kubeadm join state; resetting before retry."
    kubeadm reset -f
fi

# Use the EC2 instance ID as a stable, DNS-compatible Kubernetes node name.
TOKEN=$(curl -fsS -X PUT \
    "http://169.254.169.254/latest/api/token" \
    -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")

INSTANCE_ID=$(curl -fsS \
    -H "X-aws-ec2-metadata-token: $TOKEN" \
    http://169.254.169.254/latest/meta-data/instance-id)

# Wait for Control Plane to publish Join Command
echo "[INFO] Waiting for Join Command..."

while true; do

    JOIN_COMMAND=$(aws ssm get-parameter \
        --region "$AWS_REGION" \
        --name "$JOIN_PARAMETER_NAME" \
        --with-decryption \
        --query 'Parameter.Value' \
        --output text 2>/dev/null || true)

    if [[ "$JOIN_COMMAND" == kubeadm\ join* ]]; then
        read -r -a JOIN_ARGS <<<"$JOIN_COMMAND"

        if [[ ${#JOIN_ARGS[@]} -lt 3 || "${JOIN_ARGS[0]}" != "kubeadm" || "${JOIN_ARGS[1]}" != "join" ]]; then
            echo "[ERROR] Invalid kubeadm join command received."
            exit 1
        fi

        echo "[INFO] Join Command received. Joining cluster..."

        if kubeadm join "${JOIN_ARGS[@]:2}" \
            --cri-socket="$CRI_SOCKET" \
            --node-name="$INSTANCE_ID"; then
            install -d -m 0755 "$(dirname "$JOINED_MARKER")"
            touch "$JOINED_MARKER"
            echo "[INFO] Successfully joined Kubernetes cluster."
            break
        fi

        echo "[WARN] kubeadm join failed. Retrying in 30 seconds..."
        kubeadm reset -f || true
        sleep 30
    else
        echo "[INFO] Join Command not available. Retrying in 15 seconds..."
        sleep 15
    fi
done

echo "====================================="
echo "[INFO] Worker bootstrap completed"
echo "====================================="
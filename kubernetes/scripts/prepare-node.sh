#!/bin/bash

set -euo pipefail

echo "[INFO] Preparing Kubernetes node..."

if ! command -v aws >/dev/null 2>&1; then
    echo "[ERROR] AWS CLI is missing from the AMI; rebuild the Kubernetes AMI."
    exit 1
fi

# Disable swap
swapoff -a

# Disable swap permanently
sed -i '/ swap / s/^/#/' /etc/fstab

# Load kernel modules
cat <<EOF >/etc/modules-load.d/k8s.conf
overlay
br_netfilter
EOF

modprobe overlay
modprobe br_netfilter

# Configure kernel networking
cat <<EOF >/etc/sysctl.d/99-kubernetes-cri.conf
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
EOF

sysctl --system

# Ensure containerd is configured
mkdir -p /etc/containerd

if [ ! -f /etc/containerd/config.toml ]; then
    containerd config default > /etc/containerd/config.toml
fi

# Enable SystemdCgroup
sed -i \
    's/SystemdCgroup = false/SystemdCgroup = true/' \
    /etc/containerd/config.toml

# Enable services
systemctl daemon-reload
systemctl enable containerd
systemctl restart containerd

systemctl enable kubelet
systemctl restart kubelet || true

echo "[INFO] Node preparation completed."
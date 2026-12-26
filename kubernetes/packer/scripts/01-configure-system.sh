#!/bin/bash

set -euo pipefail

echo "======================================"
echo "Configuring Linux for Kubernetes"
echo "======================================"

# --------------------------------------------------
# Disable swap
# --------------------------------------------------

swapoff -a

# Disable swap permanently
sed -i '/[[:space:]]swap[[:space:]]/ s/^/#/' /etc/fstab


# --------------------------------------------------
# Load kernel modules
# --------------------------------------------------

cat <<EOF > /etc/modules-load.d/k8s.conf
overlay
br_netfilter
EOF

modprobe overlay
modprobe br_netfilter


# --------------------------------------------------
# Configure sysctl
# --------------------------------------------------

cat <<EOF > /etc/sysctl.d/k8s.conf
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
EOF

sysctl --system


# --------------------------------------------------
# Install basic dependencies
# --------------------------------------------------

apt-get update

apt-get install -y \
    ca-certificates \
    curl \
    gnupg \
    apt-transport-https \
    conntrack \
    socat \
    ipset \
    ebtables \
    ethtool


echo "Linux configuration completed."
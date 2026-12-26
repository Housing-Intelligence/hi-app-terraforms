#!/bin/bash

set -euo pipefail

echo "======================================"
echo "Installing containerd"
echo "======================================"

apt-get update

apt-get install -y containerd


# --------------------------------------------------
# Generate containerd configuration
# --------------------------------------------------

mkdir -p /etc/containerd

containerd config default > /etc/containerd/config.toml


# --------------------------------------------------
# Configure systemd cgroup driver
# --------------------------------------------------

sed -i \
    's/SystemdCgroup = false/SystemdCgroup = true/g' \
    /etc/containerd/config.toml


# --------------------------------------------------
# Enable containerd
# --------------------------------------------------

systemctl enable containerd

systemctl restart containerd


# --------------------------------------------------
# Verify
# --------------------------------------------------

systemctl is-active containerd

containerd --version

echo "containerd installation completed."
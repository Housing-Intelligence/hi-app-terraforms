#!/bin/bash

set -euo pipefail

echo "======================================"
echo "Installing Kubernetes"
echo "======================================"

: "${KUBERNETES_MINOR_VERSION:?Missing Kubernetes minor version}"

: "${KUBERNETES_VERSION:?Missing Kubernetes version}"


# --------------------------------------------------
# Add Kubernetes repository
# --------------------------------------------------

apt-get update

apt-get install -y \
    ca-certificates \
    curl


mkdir -p /etc/apt/keyrings


curl -fsSL \
    "https://pkgs.k8s.io/core:/stable:/v${KUBERNETES_MINOR_VERSION}/deb/Release.key" \
    -o /etc/apt/keyrings/kubernetes-apt-keyring.asc


chmod 644 /etc/apt/keyrings/kubernetes-apt-keyring.asc


cat <<EOF > /etc/apt/sources.list.d/kubernetes.list
deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.asc] https://pkgs.k8s.io/core:/stable:/v${KUBERNETES_MINOR_VERSION}/deb/ /
EOF


apt-get update


# --------------------------------------------------
# Resolve exact Debian package version
# --------------------------------------------------

PACKAGE_VERSION=$(
    apt-cache madison kubelet |
    awk -F'|' -v version="${KUBERNETES_VERSION}" '
        {
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2)
            if (index($2, version "-") == 1) {
                print $2
                exit
            }
        }
    '
)


if [ -z "${PACKAGE_VERSION}" ]; then
    echo "ERROR: Kubernetes package version not found."
    echo "Requested version: ${KUBERNETES_VERSION}"

    apt-cache madison kubelet

    exit 1
fi


echo "Installing Kubernetes package: ${PACKAGE_VERSION}"


# --------------------------------------------------
# Install Kubernetes components
# --------------------------------------------------

apt-get install -y \
    "kubelet=${PACKAGE_VERSION}" \
    "kubeadm=${PACKAGE_VERSION}" \
    "kubectl=${PACKAGE_VERSION}"


# Prevent automatic upgrades
apt-mark hold kubelet kubeadm kubectl


# --------------------------------------------------
# Enable kubelet
# --------------------------------------------------

systemctl enable kubelet

# Do not initialize a cluster here.
# kubelet may restart until kubeadm init/join is executed.

systemctl stop kubelet || true


# --------------------------------------------------
# Pre-pull Kubernetes images
# --------------------------------------------------

systemctl start containerd

kubeadm config images pull \
    --kubernetes-version "v${KUBERNETES_VERSION}"


# --------------------------------------------------
# Verify
# --------------------------------------------------

kubeadm version

kubelet --version

kubectl version --client

containerd --version


echo "======================================"
echo "Kubernetes installation completed"
echo "======================================"
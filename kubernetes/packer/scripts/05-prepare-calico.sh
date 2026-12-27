#!/usr/bin/env bash

set -euo pipefail

: "${CALICO_VERSION:?CALICO_VERSION must be provided}"

MANIFEST_PATH="/opt/kubernetes/calico.yaml"
MANIFEST_URL="https://raw.githubusercontent.com/projectcalico/calico/v${CALICO_VERSION}/manifests/calico.yaml"

echo "[INFO] Downloading Calico ${CALICO_VERSION} manifest..."
sudo curl -fsSL "$MANIFEST_URL" -o "$MANIFEST_PATH"
sudo sed -i 's/imagePullPolicy: Always/imagePullPolicy: IfNotPresent/g' "$MANIFEST_PATH"

mapfile -t CALICO_IMAGES < <(
    awk '$1 == "image:" { gsub(/"/, "", $2); print $2 }' "$MANIFEST_PATH" |
        sort -u
)

if [[ ${#CALICO_IMAGES[@]} -eq 0 ]]; then
    echo "[ERROR] No container images were found in the Calico manifest."
    exit 1
fi

for image in "${CALICO_IMAGES[@]}"; do
    echo "[INFO] Caching Calico image: $image"
    sudo ctr -n k8s.io images pull "$image"
done

sudo chmod 0644 "$MANIFEST_PATH"
echo "[INFO] Calico manifest and images are ready."

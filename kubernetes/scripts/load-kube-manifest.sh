
#!/bin/bash
set -Eeuo pipefail

IMDS="http://169.254.169.254"
LOCAL_DIR="/opt/kubernetes-manifests"
KUBECONFIG="${KUBECONFIG:-/etc/kubernetes/admin.conf}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

export KUBECONFIG

if [[ ! -r "$KUBECONFIG" ]]; then
    log "ERROR: Kubernetes config is not readable: ${KUBECONFIG}"
    exit 1
fi

# -----------------------------------
# 1. Read EC2 Instance Metadata
# -----------------------------------

log "Reading EC2 metadata..."

TOKEN=$(curl -fsS -X PUT \
    "${IMDS}/latest/api/token" \
    -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")

get_metadata_tag() {
    curl -fsS \
        -H "X-aws-ec2-metadata-token: ${TOKEN}" \
        "${IMDS}/latest/meta-data/tags/instance/$1"
}

BUCKET=$(get_metadata_tag "K8sManifestBucket")
MANIFEST_PATH=$(get_metadata_tag "K8sManifestPath")

if [[ -z "$BUCKET" || -z "$MANIFEST_PATH" ]]; then
    log "ERROR: Missing S3 bucket or manifest path metadata."
    exit 1
fi

S3_PATH="s3://${BUCKET}/${MANIFEST_PATH%/}/"

log "S3 path: ${S3_PATH}"

# -----------------------------------
# 2. Download YAML configurations
# -----------------------------------

log "Downloading Kubernetes manifests..."

mkdir -p "$LOCAL_DIR"

aws s3 sync \
    "$S3_PATH" \
    "$LOCAL_DIR/" \
    --exclude "*" \
    --include "*.yaml" \
    --include "*.yml" \
    --delete

# -----------------------------------
# 3. Sort folders by numeric prefix
# -----------------------------------

log "Discovering deployment folders..."

mapfile -t FOLDERS < <(
    find "$LOCAL_DIR" \
        -mindepth 1 \
        -maxdepth 1 \
        -type d \
        -printf '%f\n' \
    | sort -V
)

if [[ ${#FOLDERS[@]} -eq 0 ]]; then
    log "ERROR: No deployment folders found."
    exit 1
fi

# -----------------------------------
# 4. Apply YAML folder by folder
# -----------------------------------

for folder in "${FOLDERS[@]}"; do

    FOLDER_PATH="${LOCAL_DIR}/${folder}"

    log "=================================="
    log "Deploying stage: ${folder}"
    log "=================================="

    mapfile -t FILES < <(
        find "$FOLDER_PATH" \
            -type f \
            \( -name "*.yaml" -o -name "*.yml" \) \
            | sort -V
    )

    if [[ ${#FILES[@]} -eq 0 ]]; then
        log "No YAML files found in ${folder}, skipping."
        continue
    fi

    for file in "${FILES[@]}"; do
        log "Applying: ${file}"

        kubectl apply -f "$file"
    done

    log "Stage ${folder} completed."

done

log "All Kubernetes manifests deployed successfully."

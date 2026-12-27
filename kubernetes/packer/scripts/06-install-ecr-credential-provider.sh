#!/usr/bin/env bash
set -euo pipefail

: "${AWS_REGION:?AWS_REGION must be set}"
: "${ECR_CREDENTIAL_PROVIDER_VERSION:?ECR_CREDENTIAL_PROVIDER_VERSION must be set}"

go_version="1.24.4"
go_sha256="77e5da33bb72aeaef1ba4418b6fe511bc4d041873cbf82e5aa6318740df98717"
work_dir="$(mktemp -d /tmp/kubelet-ecr-credential-provider.XXXXXX)"
trap 'rm -rf "$work_dir"' EXIT

archive="${work_dir}/go.tar.gz"
curl -fsSL "https://go.dev/dl/go${go_version}.linux-amd64.tar.gz" -o "$archive"
echo "${go_sha256}  ${archive}" | sha256sum --check

mkdir -p "${work_dir}/go" "${work_dir}/bin"
tar -xzf "$archive" -C "${work_dir}/go" --strip-components=1

PATH="${work_dir}/go/bin:${PATH}" \
  GOBIN="${work_dir}/bin" \
  go install "k8s.io/cloud-provider-aws/cmd/ecr-credential-provider@${ECR_CREDENTIAL_PROVIDER_VERSION}"

sudo install -d -m 0755 /usr/local/libexec/kubelet-credential-providers
sudo install -m 0755 \
  "${work_dir}/bin/ecr-credential-provider" \
  /usr/local/libexec/kubelet-credential-providers/ecr-credential-provider

sudo tee /etc/kubernetes/ecr-credential-provider-config.yaml >/dev/null <<EOF
apiVersion: kubelet.config.k8s.io/v1
kind: CredentialProviderConfig
providers:
  - name: ecr-credential-provider
    matchImages:
      - "*.dkr.ecr.${AWS_REGION}.amazonaws.com"
    defaultCacheDuration: "12h"
    apiVersion: credentialprovider.kubelet.k8s.io/v1
EOF

sudo tee /etc/default/kubelet >/dev/null <<'EOF'
KUBELET_EXTRA_ARGS="--image-credential-provider-config=/etc/kubernetes/ecr-credential-provider-config.yaml --image-credential-provider-bin-dir=/usr/local/libexec/kubelet-credential-providers"
EOF

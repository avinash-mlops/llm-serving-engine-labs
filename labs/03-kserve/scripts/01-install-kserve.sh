#!/usr/bin/env bash
# Installs KServe in "Standard" mode (plain Deployments, no Knative, no Istio) with Helm.
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
source "$REPO_ROOT/setup/scripts/assert-kind-context.sh"

KSERVE_VERSION=v0.21.0
CERT_MANAGER_VERSION=v1.17.0   # the version KServe v0.21 is tested with

echo "=== 1/4 cert-manager: issues the TLS certificates for KServe's admission webhooks ==="
helm repo add jetstack https://charts.jetstack.io --force-update >/dev/null
helm upgrade -i cert-manager jetstack/cert-manager \
  --namespace cert-manager --create-namespace \
  --version "$CERT_MANAGER_VERSION" \
  --set crds.enabled=true \
  --wait

echo "=== 2/4 KServe CRDs: teaches Kubernetes the new kinds (InferenceService, ServingRuntime...) ==="
helm upgrade -i kserve-crd oci://ghcr.io/kserve/charts/kserve-crd \
  --version "$KSERVE_VERSION" \
  --namespace kserve --create-namespace \
  --wait

echo "=== 3/4 KServe controller: watches InferenceServices and creates Deployments for them ==="
helm upgrade -i kserve-resources oci://ghcr.io/kserve/charts/kserve-resources \
  --version "$KSERVE_VERSION" \
  --namespace kserve \
  --set kserve.version="$KSERVE_VERSION" \
  --set kserve.controller.deploymentMode=Standard \
  --wait

echo "=== 4/4 Serving runtimes: ready-made server images per model format (huggingface, sklearn, ...) ==="
helm upgrade -i kserve-runtime-configs oci://ghcr.io/kserve/charts/kserve-runtime-configs \
  --version "$KSERVE_VERSION" \
  --namespace kserve \
  --set kserve.version="$KSERVE_VERSION" \
  --set kserve.servingruntime.enabled=true \
  --set kserve.llmisvcConfigs.enabled=false \
  --wait

kubectl -n kserve get pods
echo
kubectl get clusterservingruntimes

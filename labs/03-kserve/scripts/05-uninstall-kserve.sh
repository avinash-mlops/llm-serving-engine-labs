#!/usr/bin/env bash
# Removes KServe and cert-manager from the cluster (frees about 400 MB of memory).
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
source "$REPO_ROOT/setup/scripts/assert-kind-context.sh"
helm uninstall kserve-runtime-configs kserve-resources -n kserve --ignore-not-found
helm uninstall kserve-crd -n kserve --ignore-not-found
helm uninstall cert-manager -n cert-manager --ignore-not-found
kubectl delete namespace kserve cert-manager --ignore-not-found

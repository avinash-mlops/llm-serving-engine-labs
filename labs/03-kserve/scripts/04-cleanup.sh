#!/usr/bin/env bash
# Deletes the InferenceService. KServe removes the Deployment, Service and HPA it created.
# KServe itself stays installed. To remove it as well, run ./scripts/05-uninstall-kserve.sh
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
source "$REPO_ROOT/setup/scripts/assert-kind-context.sh"
cd "$(dirname "$0")/.."
kubectl delete -f manifests/qwen-isvc.yaml --ignore-not-found --wait
kubectl -n llm-lab get pods

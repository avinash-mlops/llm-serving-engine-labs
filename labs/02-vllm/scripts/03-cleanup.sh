#!/usr/bin/env bash
# Removes the chat UI and vLLM. The cluster and downloaded model stay in place.
set -euo pipefail
cd "$(dirname "$0")/.."
kubectl delete -f manifests/ui_deployment.yaml --ignore-not-found
kubectl delete -f manifests/vllm.yaml --ignore-not-found

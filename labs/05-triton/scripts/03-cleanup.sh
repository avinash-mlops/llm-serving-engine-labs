#!/usr/bin/env bash
# Removes Triton and its model repository ConfigMap.
set -euo pipefail
cd "$(dirname "$0")/.."
kubectl delete -f manifests/triton-chat-ui.yaml --ignore-not-found
kubectl delete -f manifests/triton.yaml --ignore-not-found
kubectl -n llm-lab delete configmap triton-model-repo --ignore-not-found

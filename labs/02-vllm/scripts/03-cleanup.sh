#!/usr/bin/env bash
# Removes vLLM. The cluster and the downloaded model stay, ready for the next lab.
set -euo pipefail
cd "$(dirname "$0")/.."
kubectl delete -f manifests/vllm.yaml --ignore-not-found

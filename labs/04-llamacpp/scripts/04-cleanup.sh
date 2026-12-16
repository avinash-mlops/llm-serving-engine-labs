#!/usr/bin/env bash
# Removes the llama.cpp server. The GGUF file stays in the volume.
set -euo pipefail
cd "$(dirname "$0")/.."
kubectl delete -f manifests/llamacpp.yaml --ignore-not-found

#!/usr/bin/env bash
# Downloads the 4-bit GGUF version of the model into the model-store volume.
set -euo pipefail
cd "$(dirname "$0")/.."

kubectl -n llm-lab delete job download-gguf --ignore-not-found
kubectl apply -f manifests/download-gguf-job.yaml
kubectl -n llm-lab wait --for=condition=Ready pod -l job-name=download-gguf --timeout=300s || true
kubectl -n llm-lab logs -f job/download-gguf
kubectl -n llm-lab wait --for=condition=complete job/download-gguf --timeout=600s

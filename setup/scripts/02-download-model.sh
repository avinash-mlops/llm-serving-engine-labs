#!/usr/bin/env bash
# Creates the model-store volume and runs the Job that downloads the model into it.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/assert-kind-context.sh

kubectl apply -f manifests/model-store.yaml

# A finished Job cannot be re-run, so remove the old one first (the files stay in the volume).
kubectl -n llm-lab delete job download-model --ignore-not-found
kubectl apply -f manifests/download-model-job.yaml

echo "Downloading (about 1 GB, usually 2 to 5 minutes)..."
kubectl -n llm-lab wait --for=condition=Ready pod -l job-name=download-model --timeout=300s || true
kubectl -n llm-lab logs -f job/download-model
kubectl -n llm-lab wait --for=condition=complete job/download-model --timeout=900s
echo "Model is in the model-store volume."

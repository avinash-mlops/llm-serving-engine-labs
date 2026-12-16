#!/usr/bin/env bash
# Deploys vLLM and waits until the model is loaded and the server is ready.
set -euo pipefail
cd "$(dirname "$0")/.."

kubectl apply -f manifests/vllm.yaml

echo "First run pulls a ~2 GB image, then loads the model. This can take 5 to 10 minutes."
echo "To watch it live in another terminal:  kubectl -n llm-lab logs -f deploy/vllm"
kubectl -n llm-lab rollout status deploy/vllm --timeout=20m
kubectl -n llm-lab get pods -l app=vllm -o wide

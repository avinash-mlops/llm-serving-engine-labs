#!/usr/bin/env bash
# Deploys the llama.cpp server and waits until it is ready.
set -euo pipefail
cd "$(dirname "$0")/.."

kubectl apply -f manifests/llamacpp.yaml
kubectl -n llm-lab rollout status deploy/llamacpp --timeout=10m
kubectl -n llm-lab get pods -l app=llamacpp

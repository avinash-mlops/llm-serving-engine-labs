#!/usr/bin/env bash
# Creates the local kind cluster "llm-lab". Safe to run twice.
set -euo pipefail
cd "$(dirname "$0")/.."

if kind get clusters 2>/dev/null | grep -qx llm-lab; then
  echo "Cluster llm-lab already exists."
else
  kind create cluster --config kind-cluster.yaml
fi

kubectl config use-context kind-llm-lab
kubectl wait --for=condition=Ready node --all --timeout=180s
kubectl get nodes -o wide

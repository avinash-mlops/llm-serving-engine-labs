#!/usr/bin/env bash
# Creates the local kind cluster "llm-lab". Safe to run twice.
set -euo pipefail
cd "$(dirname "$0")/.."

CLUSTER_NAME="llm-lab"
KIND_CONTEXT="kind-${CLUSTER_NAME}"
KIND_NODE="${CLUSTER_NAME}-control-plane"

if kind get clusters 2>/dev/null | grep -qx "$CLUSTER_NAME"; then
  echo "Cluster llm-lab already exists."
else
  kind create cluster --config kind-cluster.yaml
fi

kubectl config use-context "$KIND_CONTEXT"
source scripts/assert-kind-context.sh
kubectl wait --for=condition=Ready "node/$KIND_NODE" --timeout=180s
kubectl get nodes -o wide

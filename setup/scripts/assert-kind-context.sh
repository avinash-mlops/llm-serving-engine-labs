#!/usr/bin/env bash
# Source before lab/setup kubectl operations to avoid applying them to another cluster.
EXPECTED_CONTEXT="kind-llm-lab"
EXPECTED_NODE="llm-lab-control-plane"
CURRENT_CONTEXT="$(kubectl config current-context 2>/dev/null || true)"

if [[ "$CURRENT_CONTEXT" != "$EXPECTED_CONTEXT" ]]; then
  echo "Wrong Kubernetes context: ${CURRENT_CONTEXT:-<none>}" >&2
  echo "Expected $EXPECTED_CONTEXT with node $EXPECTED_NODE." >&2
  echo "Run ./setup/scripts/01-create-cluster.sh to select or create it." >&2
  exit 1
fi

if ! kubectl get node "$EXPECTED_NODE" >/dev/null 2>&1; then
  echo "Expected node $EXPECTED_NODE was not found in context $EXPECTED_CONTEXT." >&2
  echo "Run ./setup/scripts/01-create-cluster.sh, then retry." >&2
  exit 1
fi

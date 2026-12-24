#!/usr/bin/env bash
# Deletes the llm-lab cluster and everything in it, including the downloaded model.
# Other kind clusters on this machine are not touched.
set -euo pipefail
#kind delete cluster --name llm-lab
kubectl delete namespace llm-lab

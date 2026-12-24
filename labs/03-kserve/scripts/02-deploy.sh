#!/usr/bin/env bash
# Creates the InferenceService and shows everything KServe generated from it.
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
source "$REPO_ROOT/setup/scripts/assert-kind-context.sh"
cd "$(dirname "$0")/.."

kubectl apply -f manifests/qwen-isvc.yaml

echo "First run pulls a ~4 GB image. This can take 5 to 10 minutes."
echo "To watch it in another terminal:  kubectl -n llm-lab get pods -w"
# Poll the Ready condition. (kubectl wait can hang here: KServe does not update
# status.observedGeneration after you edit an InferenceService.)
for i in $(seq 1 120); do
  ready=$(kubectl -n llm-lab get isvc qwen -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
  [ "$ready" = "True" ] && break
  [ "$i" = 120 ] && { echo "Not ready after 20 minutes. Check: kubectl -n llm-lab describe isvc qwen"; exit 1; }
  sleep 10
done

echo
echo "=== The InferenceService ==="
kubectl -n llm-lab get isvc qwen

echo
echo "=== What KServe created from it ==="
kubectl -n llm-lab get deploy,svc,hpa,pods -l serving.kserve.io/inferenceservice=qwen

#!/usr/bin/env bash
# Packs the app code into a ConfigMap, creates the RayService and waits until the app is running.
set -euo pipefail
cd "$(dirname "$0")/.."

kubectl -n llm-lab create configmap qwen-app --from-file=app/qwen_app.py \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f manifests/rayservice.yaml

echo "First run pulls a ~1 GB image and installs PyTorch on the worker. This can take 5 to 15 minutes."
echo "To watch it in another terminal:  kubectl -n llm-lab get pods -w"
for i in $(seq 1 120); do
  status=$(kubectl -n llm-lab get rayservice qwen -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
  [ "$status" = "True" ] && break
  [ "$i" = 120 ] && { echo "Not ready after 20 minutes. Check: kubectl -n llm-lab describe rayservice qwen"; exit 1; }
  sleep 10
done

kubectl -n llm-lab get rayservice qwen
echo
kubectl -n llm-lab get pods,svc -l ray.io/cluster -o wide 2>/dev/null || kubectl -n llm-lab get pods,svc

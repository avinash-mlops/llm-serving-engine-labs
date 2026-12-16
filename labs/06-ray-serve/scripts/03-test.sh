#!/usr/bin/env bash
# Sends the same question as the other labs to the Ray Serve app, and shows the app status.
set -euo pipefail

PORT="${PORT:-8000}"
kubectl -n llm-lab port-forward svc/qwen-serve-svc "$PORT:8000" >/dev/null &
PF=$!
trap 'kill $PF 2>/dev/null || true' EXIT
for _ in $(seq 1 30); do curl -sf "http://localhost:$PORT/v1/models" >/dev/null && break; sleep 1; done

echo "=== Ray Serve application status (from the RayService object) ==="
kubectl -n llm-lab get rayservice qwen -o json \
  | jq '.status.activeServiceStatus.applicationStatuses | map_values({status, deployments: (.serveDeploymentStatuses | map_values(.status))})'

echo
echo "=== GET /v1/models ==="
curl -s "http://localhost:$PORT/v1/models" | jq -c .

echo
echo "=== POST /v1/chat/completions (same question as Lab 02) ==="
curl -s "http://localhost:$PORT/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -d '{
        "messages": [{"role": "user", "content": "Explain Kubernetes in two short sentences."}],
        "max_tokens": 80
      }' | jq '{answer: .choices[0].message.content, usage}'

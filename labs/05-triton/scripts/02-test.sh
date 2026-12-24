#!/usr/bin/env bash
# Calls Triton's standard endpoints and asks the model a question.
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
source "$REPO_ROOT/setup/scripts/assert-kind-context.sh"

PORT="${PORT:-8000}"
kubectl -n llm-lab port-forward svc/triton "$PORT:8000" 8002:8002 >/dev/null &
PF=$!
trap 'kill $PF 2>/dev/null || true' EXIT
for _ in $(seq 1 30); do curl -sf "http://localhost:$PORT/v2/health/ready" >/dev/null && break; sleep 1; done

echo "=== GET /v2: server name, version and extensions ==="
curl -s "http://localhost:$PORT/v2" | jq '{name, version, extensions}'

echo
echo "=== POST /v2/repository/index: models found in the model repository ==="
curl -s -X POST "http://localhost:$PORT/v2/repository/index" | jq -c '.[]'

echo
echo "=== GET /v2/models/qwen/config: the config.pbtxt as Triton understood it ==="
curl -s "http://localhost:$PORT/v2/models/qwen/config" | jq -c '{name, backend, input: [.input[] | {name, data_type}], output: [.output[] | {name, data_type}]}'

echo
echo "=== POST /v2/models/qwen/generate (same question as Lab 02) ==="
curl -s "http://localhost:$PORT/v2/models/qwen/generate" \
  -H "Content-Type: application/json" \
  -d '{"text_input": "Explain Kubernetes in two short sentences.", "max_tokens": 80}' | jq .

echo
echo "=== POST /v2/models/qwen/infer: the general tensor API every Triton model has ==="
curl -s "http://localhost:$PORT/v2/models/qwen/infer" \
  -H "Content-Type: application/json" \
  -d '{"inputs": [
        {"name": "text_input", "datatype": "BYTES", "shape": [1], "data": ["Name three planets."]},
        {"name": "max_tokens", "datatype": "INT32", "shape": [1], "data": [40]}
      ]}' | jq -c '.outputs[0] | {name, datatype, data}'

echo
echo "=== Metrics on port 8002 ==="
curl -s "http://localhost:8002/metrics" | grep -E '^nv_inference_(request_success|count|exec_count)\{' || true

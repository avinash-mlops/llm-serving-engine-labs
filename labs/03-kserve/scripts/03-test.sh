#!/usr/bin/env bash
# Calls the model through both APIs the KServe Hugging Face server offers.
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
source "$REPO_ROOT/setup/scripts/assert-kind-context.sh"

PORT="${PORT:-8080}"
kubectl -n llm-lab port-forward svc/qwen-predictor "$PORT:80" >/dev/null &
PF=$!
trap 'kill $PF 2>/dev/null || true' EXIT
for _ in $(seq 1 30); do curl -sf "http://localhost:$PORT/v1/models" >/dev/null && break; sleep 1; done

echo "=== KServe protocol: GET /v1/models ==="
curl -s "http://localhost:$PORT/v1/models" | jq -c .

echo
echo "=== KServe protocol: is the model ready? GET /v1/models/qwen ==="
curl -s "http://localhost:$PORT/v1/models/qwen" | jq -c .

echo
echo "=== OpenAI protocol: POST /openai/v1/chat/completions (same question as Lab 02) ==="
curl -s "http://localhost:$PORT/openai/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -d '{
        "model": "qwen",
        "messages": [{"role": "user", "content": "Explain Kubernetes in two short sentences."}],
        "max_tokens": 80,
        "temperature": 0.2
      }' | jq '{answer: .choices[0].message.content, usage: {prompt_tokens: .usage.prompt_tokens, completion_tokens: .usage.completion_tokens}}'

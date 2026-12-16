#!/usr/bin/env bash
# Opens a tunnel to the vLLM Service and sends real requests to the OpenAI-compatible API.
set -euo pipefail

PORT="${PORT:-8000}"
kubectl -n llm-lab port-forward svc/vllm "$PORT:8000" >/dev/null &
PF=$!
trap 'kill $PF 2>/dev/null || true' EXIT

# wait until the tunnel answers
for _ in $(seq 1 30); do curl -sf "http://localhost:$PORT/health" >/dev/null && break; sleep 1; done

echo "=== GET /v1/models: which model is this server serving? ==="
curl -s "http://localhost:$PORT/v1/models" | jq '.data[] | {id, root, max_model_len}'

echo
echo "=== POST /v1/chat/completions ==="
curl -s "http://localhost:$PORT/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -d '{
        "model": "qwen2.5-0.5b-instruct",
        "messages": [{"role": "user", "content": "Explain Kubernetes in two short sentences."}],
        "max_tokens": 80,
        "temperature": 0.2
      }' | jq '{answer: .choices[0].message.content, usage}'

echo
echo "=== Same request, streamed token by token ==="
curl -sN "http://localhost:$PORT/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -d '{
        "model": "qwen2.5-0.5b-instruct",
        "messages": [{"role": "user", "content": "Name three planets."}],
        "max_tokens": 60,
        "stream": true
      }' | sed -n 's/^data: //p' | grep -v '\[DONE\]' | jq -j '.choices[0].delta.content // empty'
echo

echo
echo "=== GET /metrics: a few of the Prometheus metrics vLLM exposes ==="
curl -s "http://localhost:$PORT/metrics" | grep -E '^vllm:(num_requests_running|prompt_tokens_total|generation_tokens_total)' || true

#!/usr/bin/env bash
# Sends the same requests as Lab 02 and shows memory use and speed.
set -euo pipefail

PORT="${PORT:-8080}"
kubectl -n llm-lab port-forward svc/llamacpp "$PORT:8080" >/dev/null &
PF=$!
trap 'kill $PF 2>/dev/null || true' EXIT
for _ in $(seq 1 30); do curl -sf "http://localhost:$PORT/health" >/dev/null && break; sleep 1; done

echo "=== GET /v1/models ==="
curl -s "http://localhost:$PORT/v1/models" | jq '.data[] | {id, meta: {n_params: .meta.n_params, size_bytes: .meta.size, n_ctx_train: .meta.n_ctx_train}}'

echo
echo "=== POST /v1/chat/completions (same question as Lab 02) ==="
curl -s "http://localhost:$PORT/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -d '{
        "model": "qwen2.5-0.5b-instruct-q4",
        "messages": [{"role": "user", "content": "Explain Kubernetes in two short sentences."}],
        "max_tokens": 80,
        "temperature": 0.2
      }' | jq '{answer: .choices[0].message.content, usage, speed: {prompt_tokens_per_second: .timings.prompt_per_second, generated_tokens_per_second: .timings.predicted_per_second}}'

echo
echo "=== Memory used by the pod ==="
kubectl -n llm-lab exec deploy/llamacpp -- sh -c 'cat /sys/fs/cgroup/memory.current 2>/dev/null || cat /sys/fs/cgroup/memory/memory.usage_in_bytes' \
  | awk '{printf "%.0f MiB\n", $1/1024/1024}'

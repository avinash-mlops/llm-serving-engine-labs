#!/usr/bin/env bash
# Starts vLLM and chat UI tunnels, tests the OpenAI-compatible API, then leaves
# both tunnels running so the UI can be tried in a browser. Press Ctrl-C to stop.
set -euo pipefail

NAMESPACE="llm-lab"
PORT="${PORT:-8000}"
UI_PORT="${UI_PORT:-8080}"
PF_PIDS=()

cleanup() {
  for pid in "${PF_PIDS[@]}"; do
    kill "$pid" 2>/dev/null || true
  done
  for pid in "${PF_PIDS[@]}"; do
    wait "$pid" 2>/dev/null || true
  done
}
trap cleanup EXIT
trap 'exit 130' INT TERM

kubectl -n "$NAMESPACE" port-forward svc/vllm "$PORT:8000" >/dev/null 2>&1 &
VLLM_PF=$!
PF_PIDS+=("$VLLM_PF")
kubectl -n "$NAMESPACE" port-forward svc/vllm-chat-ui "$UI_PORT:80" >/dev/null 2>&1 &
UI_PF=$!
PF_PIDS+=("$UI_PF")

wait_for_url() {
  local url="$1"
  local label="$2"
  for _ in $(seq 1 60); do
    if curl -sf "$url" >/dev/null; then
      echo "$label tunnel is ready: $url"
      return 0
    fi
    sleep 1
  done
  echo "ERROR: $label tunnel did not become ready at $url" >&2
  return 1
}

wait_for_url "http://localhost:$PORT/health" "vLLM"
wait_for_url "http://localhost:$UI_PORT/" "Chat UI"

echo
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

echo
echo "Both tunnels are running. Open http://localhost:$UI_PORT to try the chat UI."
echo "Press Ctrl-C to stop both port-forwards."
while kill -0 "$VLLM_PF" 2>/dev/null && kill -0 "$UI_PF" 2>/dev/null; do
  sleep 1
done
echo "A port-forward exited; stopping the test script." >&2
exit 1

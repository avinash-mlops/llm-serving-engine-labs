#!/usr/bin/env bash
# Deploy vLLM and the lightweight chat UI, then print the local UI URL.
set -euo pipefail
cd "$(dirname "$0")/.."

NAMESPACE="llm-lab"

kubectl apply -f manifests/vllm.yaml
kubectl -n "$NAMESPACE" rollout status deployment/vllm --timeout=10m

kubectl apply -f manifests/ui_deployment.yaml
kubectl -n "$NAMESPACE" rollout status deployment/vllm-chat-ui --timeout=3m

cat <<'MESSAGE'

The vLLM server and chat UI are deployed.
In another terminal, start the UI tunnel:
  kubectl -n llm-lab port-forward svc/vllm-chat-ui 8080:80
Then open:
  http://localhost:8080

Keep vLLM running while chatting. Stop the UI tunnel with Ctrl-C when finished.
MESSAGE

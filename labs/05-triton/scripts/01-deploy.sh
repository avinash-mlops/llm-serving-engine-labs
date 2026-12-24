#!/usr/bin/env bash
# Packs the model repository into a ConfigMap, deploys Triton and waits until the model is ready.
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
source "$REPO_ROOT/setup/scripts/assert-kind-context.sh"
cd "$(dirname "$0")/.."

kubectl -n llm-lab create configmap triton-model-repo \
  --from-file=config.pbtxt=model_repository/qwen/config.pbtxt \
  --from-file=model.py=model_repository/qwen/1/model.py \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f manifests/triton.yaml

echo "First run pulls a ~9 GB image, then installs PyTorch. This can take 15 to 30 minutes."
echo "To watch it in another terminal:  kubectl -n llm-lab logs -f deploy/triton"
kubectl -n llm-lab rollout status deploy/triton --timeout=40m
kubectl -n llm-lab get pods -l app=triton

kubectl apply -f manifests/triton-chat-ui.yaml
kubectl -n llm-lab rollout status deploy/triton-chat-ui --timeout=3m

cat <<'MESSAGE'

Triton and the browser chat UI are deployed.
In another terminal, start the UI tunnel:
  kubectl -n llm-lab port-forward svc/triton-chat-ui 8080:80
Then open:
  http://localhost:8080

Keep Triton running while chatting. Stop the UI tunnel with Ctrl-C when finished.
MESSAGE

#!/usr/bin/env bash
# Opens the Ray Dashboard at http://localhost:8265 (press Ctrl+C to stop).
set -euo pipefail
echo "Open http://localhost:8265 in your browser. Press Ctrl+C to stop."
kubectl -n llm-lab port-forward svc/qwen-head-svc 8265:8265

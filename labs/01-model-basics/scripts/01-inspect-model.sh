#!/usr/bin/env bash
# Opens the model-store volume and shows what a Hugging Face model is made of.
set -euo pipefail
cd "$(dirname "$0")/.."
# Git Bash on Windows rewrites paths like /models into C:/Program Files/Git/models. Turn that off.
export MSYS_NO_PATHCONV=1

M=/models/Qwen2.5-0.5B-Instruct
kubectl apply -f manifests/model-browser.yaml
kubectl -n llm-lab wait --for=condition=Ready pod/model-browser --timeout=120s

run() { kubectl -n llm-lab exec model-browser -- "$@"; }

echo; echo "=== 1. Files and sizes ==="
run ls -lh "$M"

echo; echo "=== 2. config.json: the model architecture ==="
run cat "$M/config.json"

echo; echo "=== 3. generation_config.json: default sampling settings ==="
run cat "$M/generation_config.json"

echo; echo "=== 4. First bytes of model.safetensors: a JSON header listing every tensor ==="
run sh -c "head -c 400 $M/model.safetensors | tail -c 392"
echo

echo; echo "=== 5. The chat template inside tokenizer_config.json (first lines) ==="
run sh -c "grep -o '\"chat_template\": \"[^\"]\{0,300\}' $M/tokenizer_config.json"

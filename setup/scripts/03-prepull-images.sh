#!/usr/bin/env bash
# Optional: downloads the lab images into the cluster ahead of time, so no lab waits on a download.
#   ./setup/scripts/03-prepull-images.sh          images for labs 02, 03, 04 (about 6 GB)
#   ./setup/scripts/03-prepull-images.sh --all    also labs 05 and 06 (about 16 GB more)
# Pull while no model server is running: unpacking large images is heavy for a laptop.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/assert-kind-context.sh"

images=(
  vllm/vllm-openai-cpu:v0.35.0                 # Lab 02
  kserve/huggingfaceserver:v0.21.0             # Lab 03
  ghcr.io/ggml-org/llama.cpp:server-b13360     # Lab 04
)
if [ "${1:-}" = "--all" ]; then
  images+=(
    nvcr.io/nvidia/tritonserver:26.11-py3      # Lab 05 (about 9 GB download)
    rayproject/ray:2.61.0-py312-cpu            # Lab 06
  )
fi

nodes="$(kubectl get nodes -o jsonpath='{.items[*].metadata.name}')"
if [ -z "$nodes" ]; then
  echo "No Kubernetes nodes found in the current context. Start the local cluster first."
  exit 1
fi

for img in "${images[@]}"; do
  for node in $nodes; do
    echo "=== Pulling $img into $node ==="
    docker exec "$node" crictl pull "$img"
  done
done
echo
for node in $nodes; do
  echo "=== Images on $node ==="
  docker exec "$node" crictl images | grep -E "vllm|huggingfaceserver|llama.cpp|tritonserver|rayproject" || true
done

#!/usr/bin/env bash
# Deletes the RayService (and its Ray cluster) and the app ConfigMap. KubeRay stays installed.
# To remove KubeRay as well: helm uninstall kuberay-operator -n kuberay
set -euo pipefail
cd "$(dirname "$0")/.."
kubectl delete -f manifests/rayservice.yaml --ignore-not-found --wait
kubectl -n llm-lab delete configmap qwen-app --ignore-not-found

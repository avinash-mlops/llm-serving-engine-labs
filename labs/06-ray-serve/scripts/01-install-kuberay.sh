#!/usr/bin/env bash
# Installs the KubeRay operator, which manages RayCluster, RayService and RayJob objects.
set -euo pipefail

helm repo add kuberay https://ray-project.github.io/kuberay-helm/ --force-update >/dev/null
helm upgrade -i kuberay-operator kuberay/kuberay-operator \
  --version 1.8.0 \
  --namespace kuberay --create-namespace \
  --wait

kubectl -n kuberay get pods
kubectl get crd | grep ray.io


#!/usr/bin/env bash
set -euo pipefail

echo "Using Docker Desktop Kubernetes..."

kubectl config use-context docker-desktop

echo "Checking cluster..."
kubectl get nodes

echo "Creating namespace llm-lab..."
kubectl create namespace llm-lab \
  --dry-run=client -o yaml | kubectl apply -f -

echo "Namespace status:"
kubectl get namespace llm-lab

echo "Setup completed successfully!"

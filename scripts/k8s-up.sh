#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
WITH_MONITORING="${1:-}"

echo "==> Creating kind cluster"
kind create cluster --name devops-lab --config k8s/kind-config.yaml

echo "==> Building images"
docker build -t devops-lab/backend:latest ./backend
docker build -t devops-lab/fileservice:latest ./fileservice
docker build -t devops-lab/notify:latest ./notify
kind load docker-image devops-lab/backend:latest --name devops-lab
kind load docker-image devops-lab/fileservice:latest --name devops-lab
kind load docker-image devops-lab/notify:latest --name devops-lab

echo "==> Installing Ingress NGINX"
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.11.2/deploy/static/provider/kind/deploy.yaml
kubectl wait --namespace ingress-nginx --for=condition=ready pod --selector=app.kubernetes.io/component=controller --timeout=180s

echo "==> Applying manifests"
kubectl apply -k k8s/
kubectl rollout status deployment/backend -n devops-lab --timeout=180s

if [[ "$WITH_MONITORING" == "--with-monitoring" ]]; then
  helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
  helm repo update
  helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
    -n monitoring --create-namespace -f k8s/monitoring-values.yaml
  kubectl apply -f k8s/servicemonitor.yaml
fi

echo "Done. curl -H 'Host: api.devops.local' http://localhost:8080/services/dfm/api/info"

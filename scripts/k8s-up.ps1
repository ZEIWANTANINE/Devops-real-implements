#Requires -Version 5.1
param(
  [switch]$WithMonitoring
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

Write-Host "==> Creating kind cluster"
kind create cluster --name devops-lab --config k8s/kind-config.yaml

Write-Host "==> Building images (backend + fileservice + notify)"
docker build -t devops-lab/backend:latest ./backend
docker build -t devops-lab/fileservice:latest ./fileservice
docker build -t devops-lab/notify:latest ./notify
kind load docker-image devops-lab/backend:latest --name devops-lab
kind load docker-image devops-lab/fileservice:latest --name devops-lab
kind load docker-image devops-lab/notify:latest --name devops-lab

Write-Host "==> Installing Ingress NGINX"
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.11.2/deploy/static/provider/kind/deploy.yaml
kubectl wait --namespace ingress-nginx --for=condition=ready pod --selector=app.kubernetes.io/component=controller --timeout=180s

Write-Host "==> Applying manifests (kustomize)"
kubectl apply -k k8s/

kubectl rollout status deployment/backend -n devops-lab --timeout=180s
kubectl rollout status deployment/fileservice -n devops-lab --timeout=120s
kubectl rollout status deployment/notify -n devops-lab --timeout=120s

if ($WithMonitoring) {
  Write-Host "==> Installing kube-prometheus-stack"
  helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
  helm repo update
  helm upgrade --install monitoring prometheus-community/kube-prometheus-stack `
    -n monitoring --create-namespace `
    -f k8s/monitoring-values.yaml
  kubectl apply -f k8s/servicemonitor.yaml
  Write-Host "Grafana NodePort: http://localhost:30300 (admin/admin)"
}

Write-Host ""
Write-Host "Done. Hosts: 127.0.0.1 api.devops.local"
Write-Host "  curl -H 'Host: api.devops.local' http://localhost:8080/services/dfm/api/info"
Write-Host "  curl -H 'Host: api.devops.local' http://localhost:8080/services/files/api/files/info"
Write-Host "  curl -H 'Host: api.devops.local' -X POST http://localhost:8080/services/notify/internal/api/v1/notify/changelog -H 'Content-Type: application/json' -d '{`"title`":`"hi`",`"message`":`"lab`"}'"

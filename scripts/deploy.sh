#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
minikube start --driver=docker --cpus=4 --memory=8192mb --nodes=2
kubectl config use-context minikube
kubectl get nodes
minikube addons enable metrics-server
minikube addons enable ingress
minikube image load target/tone.tar --overwrite=true
kubectl rollout status -n ingress-nginx deployment/ingress-nginx-controller --timeout=5m
kubectl apply -f k8s/app.yaml
kubectl rollout status deployment/tone --timeout=5m
kubectl get pods,svc,ingress,hpa
curl --retry 10 --retry-all-errors -fsS -H 'Host: tone.test' \
  "http://$(minikube ip)/api/sentiment?text=hello"
echo
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update
helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
  --version 75.15.1 -f monitoring/values.yaml --wait --timeout 15m
kubectl apply -f monitoring/monitor.yaml
kubectl create configmap tone-dashboard --from-file=monitoring/tone.json \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl label configmap tone-dashboard grafana_dashboard=1 --overwrite
kubectl get pods
echo 'Проверьте графики в Grafana по инструкции в README.'

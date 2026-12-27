#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-full}
case "$mode" in
  compact)
    minikube start --driver=docker --container-runtime=containerd --cpus=2 \
      --memory=2400mb --kubernetes-version=v1.34.1 --addons=metrics-server
    ;;
  full)
    minikube start --driver=docker --container-runtime=containerd --cpus=4 --memory=8192mb --nodes=2
    ;;
  *) echo 'Укажите compact или full' >&2; exit 2 ;;
esac
kubectl config use-context minikube
kubectl get nodes
if [[ "$mode" == full ]]; then
  minikube addons enable metrics-server
  minikube addons enable ingress
  kubectl rollout status -n ingress-nginx deployment/ingress-nginx-controller --timeout=5m
fi
minikube image load target/tone.tar --overwrite=true
kubectl apply -f k8s/app.yaml
if [[ "$mode" == compact ]]; then
  kubectl patch hpa tone --type=merge --patch-file profiles/compact-hpa.yaml
fi
kubectl rollout status deployment/tone --timeout=5m
kubectl get pods,svc,ingress,hpa
if [[ "$mode" == compact ]]; then
  kubectl get --raw '/api/v1/namespaces/default/services/tone:http/proxy/api/sentiment?text=hello'
  echo
  echo 'Для проверки HPA дождитесь метрик в kubectl top pods и запустите scripts/load.sh.'
  exit 0
fi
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

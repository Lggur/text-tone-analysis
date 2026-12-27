#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
chart=${CHART:-prometheus-community/kube-prometheus-stack}
if [[ -z "${CHART:-}" ]]; then
  helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update
fi
values=(-f monitoring/values.yaml)
if [[ "${1:-full}" == compact ]]; then
  values+=(-f profiles/compact-monitoring.yaml)
fi
helm upgrade --install prometheus "$chart" --version 75.15.1 "${values[@]}" --wait --timeout 15m
kubectl apply -f monitoring/monitor.yaml
kubectl create configmap tone-dashboard --from-file=monitoring/tone.json \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl label configmap tone-dashboard grafana_dashboard=1 --overwrite
kubectl rollout status statefulset/prometheus-prometheus-kube-prometheus-prometheus --timeout=10m
kubectl get pods
echo 'Проверьте графики в Grafana по инструкции в README.'

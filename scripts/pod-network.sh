#!/usr/bin/env bash
set -euo pipefail
[[ $(kubectl config current-context) == minikube ]] || exit 1
cidr=$(kubectl get node minikube -o jsonpath='{.spec.podCIDR}')
[[ "$cidr" =~ ^[0-9.]+/24$ ]] || { echo 'Ожидается локальная подсеть подов /24.' >&2; exit 1; }
rule=(-i veth+ -o veth+ -s "$cidr" -d "$cidr" -m comment --comment tone-minikube -j ACCEPT)
if [[ ${1:-} == remove ]]; then
  docker exec minikube iptables -D FORWARD "${rule[@]}"
elif ! docker exec minikube iptables -C FORWARD "${rule[@]}" 2>/dev/null; then
  docker exec minikube iptables -A FORWARD "${rule[@]}"
fi

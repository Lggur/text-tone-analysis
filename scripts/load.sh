#!/usr/bin/env bash
set -euo pipefail
workers=${1:-8}
for ((i=0;i<workers;i++)); do
  kubectl run "tone-load-$i" --labels=app=tone-load --image=busybox:1.37 --restart=Never \
    --command -- sh -c 'timeout 180 sh -c "while wget -qO /dev/null http://tone/api/sentiment?text=hello; do :; done"'
done
echo 'Нагрузка запущена на три минуты. Для наблюдения выполните kubectl get hpa tone -w'

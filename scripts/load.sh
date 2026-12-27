#!/usr/bin/env bash
set -euo pipefail
workers=${1:-8}
seconds=${2:-180}
if ! [[ "$workers" =~ ^[1-9][0-9]*$ && "$seconds" =~ ^[1-9][0-9]*$ ]]; then
  echo 'Число клиентов и длительность в секундах должны быть положительными целыми числами.' >&2
  exit 2
fi
for ((i=0;i<workers;i++)); do
  kubectl run "tone-load-$i" --labels=app=tone-load --image=busybox:1.37 --restart=Never \
    --command -- sh -c '
      end=$(($(date +%s) + $1))
      n=0
      while [ "$(date +%s)" -lt "$end" ]; do
        wget -qO /dev/null "http://tone/api/sentiment?text=hello" || exit 1
        n=$((n+1))
      done
      echo "Успешных запросов: $n"
    ' sh "$seconds"
done
echo "Клиентов запущено: $workers. Время работы каждого: $seconds с."
echo 'Для наблюдения выполните kubectl get hpa tone -w'

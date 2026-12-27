#!/usr/bin/env bash
set -euo pipefail
printf '%-32s %s\n' 'Под' 'Число классификаций'
for pod in $(kubectl get pods -l app=tone --field-selector=status.phase=Running -o jsonpath='{.items[*].metadata.name}'); do
  metrics=$(kubectl get --raw "/api/v1/namespaces/default/pods/$pod:8080/proxy/actuator/prometheus")
  awk -v name="$pod" '/^tone_predictions_total\{/ {count += $NF} END {printf "%-30s %d\n",name,count}' <<< "$metrics"
done

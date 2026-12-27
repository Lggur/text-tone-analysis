# Разработка и развертывание ИИ-приложения в Kubernetes

Сервис принимает короткие фразы на русском и английском. Например, на запрос
`GET /api/sentiment?text=hello` он отвечает `{"sentiment":"positive"}`.

Проверены восемь тестов API, запуск контейнера размером 104 МБ, запросы через Service и Ingress и полный цикл HPA в Minikube. За две минуты два клиента получили 13 387 успешных ответов. Число готовых реплик выросло с трёх до пяти и вернулось к трём.

## Запуск без кластера

Понадобятся JDK 21 и Maven 3.9. Из корня репозитория выполните

```bash
mvn clean package
java -jar target/tone-1.0.jar --server.address=127.0.0.1
```

В другом терминале проверьте ответ, готовность сервиса и счётчики.

```bash
curl 'http://localhost:8080/api/sentiment?text=hello'
curl -G http://localhost:8080/api/sentiment --data-urlencode 'text=ужасно'
curl http://localhost:8080/actuator/health/readiness
curl -s http://localhost:8080/actuator/prometheus | grep '^tone_predictions'
```

[Классификатор](src/main/java/ru/tone/Classifier.java) при запуске оценивает частоты слов в трёх учебных выборках. Для каждого класса он складывает логарифмы вероятностей известных слов со сглаживанием Лапласа. При равенстве лучших оценок или отсутствии знакомых слов возвращает `neutral`. Два других ответа — `positive` и `negative`. Пустой запрос и строка длиннее 1000 единиц UTF-16 дают HTTP 400.

Словарь мал. Фраза «не нравится» получит положительную оценку, поскольку модель пропустит «не». Тесты проверяют поведение API. Для оценки качества нужен отдельный набор размеченных фраз.

## Сборка образа на Linux

Используйте Linux x86-64 с glibc, полным JDK 21, GNU coreutils и Docker. Скрипт копирует библиотеки с машины сборки, поэтому архитектура узлов должна совпадать. После `mvn clean package` выполните

```bash
scripts/runtime.sh
docker build -t localhost/tone:1.0 .
docker image ls localhost/tone
docker save -o target/tone.tar localhost/tone:1.0
docker run --rm -p 127.0.0.1:8081:8080 localhost/tone:1.0
```

Для повторной сборки начните с `mvn clean package`. Команда удалит прежний каталог jlink и архив из target. Если архив уже есть, переходите к развёртыванию. Для сборки через Buildah вместо команд Docker подойдут `buildah bud --format docker -t localhost/tone:1.0 .` и `buildah push localhost/tone:1.0 docker-archive:target/tone.tar:localhost/tone:1.0`.

## Проверенный стенд с одним узлом

На машине с 7,6 ГиБ памяти использован Rootless Docker 28.5.2, Minikube 1.39.0, Kubernetes 1.34.1 и containerd. Кластеру выделены два ЦП и 2400 МБ. Для нового запуска понадобятся [Rootless Docker](https://docs.docker.com/engine/security/rootless/), minikube, kubectl, Helm и архив target/tone.tar. Профиль minikube и пространство имён default должны быть выделены для этого проекта.

```bash
systemctl --user start docker
docker context use rootless
scripts/deploy.sh compact
minikube addons enable ingress
kubectl rollout status -n ingress-nginx deployment/ingress-nginx-controller
docker exec minikube curl -s -H 'Host: tone.test' 'http://127.0.0.1/api/sentiment?text=hello'
```

При повторном запуске уже настроенного узла достаточно запустить службу Docker и выполнить `minikube start`. После остановки узла проверьте связь между подами.

В первом опыте BusyBox сообщил `wget: bad address 'tone'`. С самого узла работал ClusterIP, но из пода были недоступны даже IP соседних подов. Внутри узла действовала политика FORWARD DROP. Для такого случая предусмотрен `scripts/pod-network.sh`. Он добавляет внутри контейнера minikube правило только между интерфейсами veth локальной подсети подов /24. Применяйте его на отдельном учебном узле без политик изоляции. Удалить правило можно через `scripts/pod-network.sh remove`.

Для измерений интервал metrics-server был уменьшен с 60 до 15 с. Команда ниже проверяет исходное значение перед заменой. Если оно уже равно 15 с, пропустите этот шаг.

```bash
kubectl -n kube-system patch deployment metrics-server --type=json -p='[{"op":"test","path":"/spec/template/spec/containers/0/args/4","value":"--metric-resolution=60s"},{"op":"replace","path":"/spec/template/spec/containers/0/args/4","value":"--metric-resolution=15s"}]'
kubectl top pods
kubectl get hpa tone
```

После появления числового значения CPU запустите `scripts/load.sh 2 120`. В другом терминале откройте `kubectl get hpa tone -w`. Для проверки распределения запросов выполните `scripts/requests.sh`, пока работают все пять подов. После завершения сохраните `kubectl logs tone-load-0`, `kubectl logs tone-load-1` и `kubectl get events --field-selector reason=SuccessfulRescale`. Перед следующим запуском удалите только клиентов командой `kubectl delete pod -l app=tone-load`.

В профиле compact [поправка HPA](profiles/compact-hpa.yaml) ограничивает число реплик пятью и задаёт окно стабилизации при снижении нагрузки 45 с. В контрольном прогоне HPA показал 170% от запроса при цели 60%. Два дополнительных пода стали готовы через 28 и 30 с. Клиенты завершили 6724 и 6663 запроса. Через 50 с после остановки нагрузки контроллер уменьшил число реплик до трёх.

Для установки мониторинга на этом же узле выполните `scripts/monitoring.sh compact`. Профиль оставляет Grafana, оператор и Prometheus, отключает стандартные панели и сбор дополнительных системных метрик. При ограниченной памяти сначала завершите нагрузочный эксперимент.

## Вариант с двумя узлами Minikube

На Linux с запущенным Docker установите [Minikube](https://minikube.sigs.k8s.io/docs/start/), kubectl и Helm 3. Оставьте запас памяти для системы сверх запрошенных 8192 МБ. Скрипт использует профиль minikube и пространство default. Запускайте его в отдельном учебном профиле со стандартным именем.

```bash
scripts/deploy.sh
kubectl get nodes,pods,svc,ingress,hpa
kubectl top pods
curl -H 'Host: tone.test' "http://$(minikube ip)/api/sentiment?text=hello"
```

[Сценарий](scripts/deploy.sh) включает ingress и metrics-server, загружает архив, применяет [манифесты](k8s/app.yaml) и проверяет маршрут. В первом запуске контроллер Ingress может некоторое время ждать адрес. Для отдельной проверки LoadBalancer запустите `minikube tunnel` и посмотрите `kubectl get svc tone`. Пока туннель не работает, внешний IP может оставаться в состоянии pending. Service открывает также Actuator, поэтому используйте стенд только в локальной сети.

## Наблюдение за нагрузкой

Сценарий устанавливает kube-prometheus-stack 75.15.1. Метка release связывает ServiceMonitor с Prometheus. Grafana получает [дашборд](monitoring/tone.json) из ConfigMap. Пароль администратора можно получить локально. Не включайте его в снимки экрана.

```bash
kubectl get secret prometheus-grafana -o jsonpath='{.data.admin-password}' | base64 -d
kubectl port-forward svc/prometheus-grafana 3000:80
```

Откройте [панель](http://localhost:3000/d/tone/tone) под именем admin. В другом терминале дождитесь числового значения CPU в HPA и запустите нагрузку.

```bash
scripts/load.sh 8
kubectl get hpa tone -w
# После остановки наблюдения клавишами Ctrl+C
kubectl get pods -l app=tone -o wide
kubectl delete pod -l app=tone-load
```

Восемь клиентов обращаются к Service три минуты. HPA сравнивает среднее потребление с 60% от запроса 100m на под. Если нагрузка мала, повторите опыт с большим числом клиентов после очистки. Проверяйте также `kubectl describe hpa tone`. После спада нагрузки контроллер может несколько минут сохранять дополнительные реплики. График CPU процесса JVM и процент HPA имеют разные знаменатели.

Для демонстрации сохраните вывод до, во время и после нагрузки, список готовых подов, ответ Ingress и графики за тот же интервал. Остановить стенд можно командой `minikube stop`.

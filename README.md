# Анализ тональности в Kubernetes

Сервис принимает короткие фразы на русском и английском. Например, на запрос
`GET /api/sentiment?text=hello` он отвечает `{"sentiment":"positive"}`.

Проверены восемь тестов, запуск JAR и запуск Java из распакованного слоя Docker-образа (104 МБ по Buildah). Prometheus собирал метрики локального процесса, Grafana показывала их на четырёх графиках. Kubeconform принял четыре ресурса приложения, Helm сформировал манифесты стека. На машине проверки Minikube 1.39.0 вернул `DRV_NOT_DETECTED`. Запуск подов и изменение числа реплик ещё предстоит проверить в кластере.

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

## Два узла Minikube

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

# Тихий — интернет-магазин (Laravel + PostgreSQL + Nginx + Docker)

Проект запускается в двух контейнерах:

- `app` — Nginx + PHP 8.4 FPM с приложением Laravel в одном образе (он же используется для Serverless Containers); при старте автоматически выполняет миграции и заполняет каталог товарами;
- `db` — PostgreSQL 16 с данными в томе `pgdata`.

## Требования

- Сервер на Linux с выделенным (белым) IP-адресом;
- установленные Docker и Docker Compose;
- открытый входящий TCP-порт **80** (в firewall и/или security group облака).

Установка Docker (Debian/Ubuntu/Astra Linux):

```bash
sudo apt update
sudo apt upgrade -y
sudo apt update
sudo apt install ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
sudo tee /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF

sudo apt update
sudo apt install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo groupadd docker
sudo usermod -aG docker $USER
newgrp docker
sudo systemctl start docker
sudo systemctl enable --now docker
```

## Запуск

```bash
git clone https://github.com/m0nt1g3m/fkn.git
cd fkn
```

## Изменение .env
```
cp .env.example .env
sudo nano .env
```

В `.env` нужно указать:
 - в `APP_URL` бeлый ip-адрес (например, `http://0.0.0.0`), пароль БД и порт;
 - в `SHOP_BIND_IP` 


```
sudo docker compose up -d --build
```


Отдельно создавать `.env` не обязательно: в `compose.yaml` уже заданы рабочие значения по умолчанию. При желании можно создать свой файл окружения:

```bash
cp .env.example .env
nano .env
```

В `.env` можно указать свой `APP_URL` (например, `http://<БЕЛЫЙ_IP_СЕРВЕРА>`), пароль БД и порт. После изменения `.env` перезапустите контейнеры:

```bash
sudo docker compose up -d
```

## Проверка

```bash
sudo docker compose ps
sudo docker compose logs -f app
sudo docker compose logs -f db
```

Оба сервиса (`db`, `app`) должны быть в статусе `Up` (у `db` — `healthy`). Если сайт сразу после старта отдаёт 502, подождите несколько секунд: `app` выполняет миграции и сиды.

Проверить приложение из консоли сервера:

```bash
curl -I http://127.0.0.1/
```

Снаружи сайт должен открываться по `http://<БЕЛЫЙ_IP_СЕРВЕРА>/`.

## Доступ к БД снаружи

Порт PostgreSQL проброшен на хост и по умолчанию слушает все интерфейсы:

```yaml
ports:
  - "${DB_BIND_IP:-0.0.0.0}:${DB_EXPOSE_PORT:-5432}:5432"
```

Параметры можно переопределить в `.env`:

```env
DB_BIND_IP=0.0.0.0
DB_EXPOSE_PORT=5432
```

Подключение: хост `<IP_СЕРВЕРА>`, порт `5432`, база/пользователь/пароль из `DB_DATABASE`, `DB_USERNAME`, `DB_PASSWORD`.

**Важно:** не оставляйте БД с паролем по умолчанию открытой в интернет. Задайте сложный `DB_PASSWORD`, а доступ ограничьте firewall, например:

```bash
sudo ufw allow from <ВАШ_IP> to any port 5432 proto tcp
sudo ufw deny 5432/tcp
```

Чтобы БД была доступна только с самого сервера, укажите `DB_BIND_IP=127.0.0.1` в `.env` и перезапустите: `sudo docker compose up -d`.

## Остановка и обновление

Остановить контейнеры (данные БД сохранятся в томе `pgdata`):

```bash
sudo docker compose down
```

Обновить проект из репозитория и пересобрать:

```bash
git pull
sudo docker compose up -d --build
```

Полностью удалить контейнеры вместе с базой данных:

```bash
sudo docker compose down -v
```

## Возможные проблемы

- **Порт 80 занят** (например, Apache/Nginx на хосте): остановите службу на хосте или укажите другой порт в `.env`:
  ```env
  SHOP_BIND_IP=0.0.0.0
  SHOP_PORT=8080
  ```
  Тогда сайт будет доступен по `http://<БЕЛЫЙ_IP>:8080/`.
- **Сайт не открывается снаружи**: проверьте, что порт 80 открыт в firewall/security group и контейнер `app` слушает `0.0.0.0:80` (`sudo docker compose ps`).
- **Ошибка подключения к БД**: убедитесь, что контейнер `db` стал `healthy` (`sudo docker compose logs db`).
- **Нужно посмотреть ошибки Laravel**: `sudo docker compose logs app`.

## Деплой в Yandex Serverless Containers

Serverless Containers запускает **один контейнер** (без `docker compose` и без контейнера `postgres`).
Используется тот же образ из `docker/Dockerfile`: он содержит nginx + PHP-FPM + Laravel и слушает
порт из переменной `PORT`, которую сервис выставляет сам. PostgreSQL выносится в Managed Service for
PostgreSQL, а параметры подключения передаются переменными окружения ревизии — файл `.env`
в образ не попадает (`.env*` исключён в `.dockerignore`).

### 1. Сборка и push образа в Container Registry

```bash
# ID реестра из консоли (реестр yandex-cloud)
REGISTRY_ID=crphfm0vno3gah49dscg
IMAGE=cr.yandex/$REGISTRY_ID/fkn:latest

# на Mac с Apple Silicon обязателен --platform linux/amd64
docker build --platform linux/amd64 -f docker/Dockerfile -t "$IMAGE" .

# аутентификация: через yc CLI (credential helper)
yc container registry configure-docker
# или через IAM-токен
# yc iam create-token | docker login --username iam --password-stdin cr.yandex

docker push "$IMAGE"
```

### 2. Managed PostgreSQL

1. Создайте кластер Managed Service for PostgreSQL (PostgreSQL 16, та же папка/облако).
2. Создайте БД `fkn` и пользователя `fkn` с паролем.
3. Скопируйте FQDN хоста-мастера, порт подключения — `6432` (пулер Odyssey).
4. Доступ из контейнера:
   - **через VPC**: в группе безопасности кластера добавьте входящее правило TCP `6432`
     с источником `198.19.0.0/16`; сеть кластера укажите в `--network-id` при деплое ревизии
     (в сети должны быть подсети во всех зонах доступности);
   - **без VPC**: включите публичный доступ к хостам кластера и не указывайте `--network-id`.

### 3. Сервисный аккаунт и контейнер

```bash
yc iam service-account create --name fkn-sa
SA_ID=<id-сервисного-аккаунта>
yc container registry add-access-binding --id crphfm0vno3gah49dscg \
  --role container-registry.images.puller --service-account-id "$SA_ID"

yc serverless container create --name fkn
```

### 4. Ревизия контейнера

Сгенерируйте уникальный `APP_KEY`:

```bash
openssl rand -base64 32
```

Задеплойте ревизию (значения подставьте свои; `APP_KEY=base64:...`,
`APP_URL=https://<container-id>.containers.yandexcloud.net`):

```bash
yc serverless container revision deploy \
  --container-name fkn \
  --image cr.yandex/crphfm0vno3gah49dscg/fkn:latest \
  --service-account-id "$SA_ID" \
  --network-id "$NETWORK_ID" \
  --port 8080 \
  --cores 1 --memory 512MB \
  --concurrency 8 --execution-timeout 30s \
  --environment "APP_NAME=Tiho,APP_ENV=production,APP_DEBUG=false,APP_KEY=base64:<ваш-ключ>,APP_URL=https://<container-id>.containers.yandexcloud.net,DB_CONNECTION=pgsql,DB_HOST=<fqdn-хоста>,DB_PORT=6432,DB_DATABASE=fkn,DB_USERNAME=fkn,DB_PASSWORD=<пароль>,DB_SSLMODE=require,SESSION_DRIVER=cookie,CACHE_STORE=database,QUEUE_CONNECTION=sync,LOG_CHANNEL=stderr,VIEW_COMPILED_PATH=/tmp/views,DB_INIT=1"
```

Пароль БД и `APP_KEY` лучше передавать через секреты Yandex Lockbox:

```bash
  --secret "environment-variable=DB_PASSWORD,id=<id-секрета>,version-id=<id-версии>,key=password" \
  --secret "environment-variable=APP_KEY,id=<id-секрета>,version-id=<id-версии>,key=app_key"
```

При старте контейнер сам выполняет `migrate --force` и `db:seed --force` (под
`pg_advisory_lock`, чтобы параллельные холодные старты не конфликтовали; сидер использует
`updateOrInsert`). После первичной инициализации можно поставить `DB_INIT=0`, чтобы ускорить
холодные старты.

Откройте сайт наружу и получите его URL:

```bash
yc serverless container allow-unauthenticated-invoke fkn
yc serverless container get --name fkn   # поле url
```

Проверка: `curl -I <url>`. Логи — в консоли на вкладке контейнера или через
`yc serverless container logs` (если команда недоступна — смотрите логи в консоли).
При `504` на холодном старте увеличьте `--execution-timeout`.

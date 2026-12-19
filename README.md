# Тихий — интернет-магазин на Laravel

Laravel-приложение с PostgreSQL, Nginx и PHP-FPM. Проект можно запустить двумя способами:

- **на сервере (VPS) через Docker Compose** — приложение и PostgreSQL в отдельных контейнерах;
- **в Yandex Serverless Containers** — один контейнер с приложением и внешняя Managed PostgreSQL.

В обоих случаях используется один и тот же `docker/Dockerfile`.

## Состав

- `app` — Nginx + PHP 8.4-FPM + Laravel в одном образе. Внутри контейнера приложение слушает порт `8080`.
- `db` — PostgreSQL 16. Данные хранятся в Docker-томе `pgdata`.

При старте `app` автоматически выполняет миграции и заполняет каталог товарами. Это делает entrypoint `docker/php-entrypoint.sh`.

---

# Вариант 1. Запуск на сервере (VPS)

## Требования

- Linux-сервер с публичным IP;
- Docker и Docker Compose;
- открытый входящий TCP-порт **80** (или другой, если измените `SHOP_PORT`) в firewall и security group облака.

## 1. Установка Docker

Для Ubuntu/Debian:

```bash
sudo apt update
sudo apt install -y ca-certificates curl

sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") stable" | \
  sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
```

После `usermod` **переподключитесь к серверу по SSH**, чтобы применилась группа `docker`. Проверьте:

```bash
docker --version
docker compose version
docker info
```

`docker info` должен работать без `sudo`. Если пишет `permission denied`, значит вы ещё не переподключились или пользователь не добавлен в группу `docker`.

## 2. Клонирование проекта

```bash
git clone https://github.com/m0nt1g3m/fkn.git
cd fkn
```

## 3. Настройка `.env`

Создайте `.env` из примера:

```bash
cp .env.example .env
chmod 600 .env
nano .env
```

### Что обязательно изменить

| Переменная | Что указать |
|---|---|
| `APP_KEY` | Уникальный ключ приложения. Не оставляйте значение из примера. |
| `APP_URL` | Публичный адрес сайта: `http://<IP_СЕРВЕРА>` или `https://<ДОМЕН>`, без слэша в конце. |
| `DB_PASSWORD` | Сложный пароль. Он используется и приложением, и контейнером PostgreSQL. |
| `DB_BIND_IP` | Рекомендуется `127.0.0.1`, чтобы PostgreSQL не был доступен из интернета. |
| `SHOP_PORT` | `80`, если порт свободен. Если 80 занят — например, `8080`. |
| `SHOP_BIND_IP` | `0.0.0.0`, чтобы сайт был доступен по публичному IP. |

Сгенерировать `APP_KEY`:

```bash
printf 'base64:%s\n' "$(openssl rand -base64 32)"
```

Скопируйте результат в `.env`:

```env
APP_KEY=base64:полученный-ключ
```

Сгенерировать пароль БД:

```bash
openssl rand -hex 24
```

Используйте hex-пароль без символов `$`, `#` и кавычек — так проще для `.env` и Compose.

### Рекомендуемый `.env` для сервера

```env
APP_NAME=Tiho
APP_ENV=production
APP_DEBUG=false
APP_KEY=base64:СГЕНЕРИРОВАННЫЙ_КЛЮЧ
APP_URL=http://IP_СЕРВЕРА

DB_CONNECTION=pgsql
DB_HOST=db
DB_PORT=5432
DB_DATABASE=fkn
DB_USERNAME=fkn
DB_PASSWORD=СГЕНЕРИРОВАННЫЙ_ПАРОЛЬ
DB_SSLMODE=prefer

SESSION_DRIVER=file
CACHE_STORE=file
QUEUE_CONNECTION=sync
LOG_CHANNEL=stderr

SHOP_BIND_IP=0.0.0.0
SHOP_PORT=80

DB_BIND_IP=127.0.0.1
DB_EXPOSE_PORT=5432

DB_INIT=1
DB_CONNECT_ATTEMPTS=10
```

Что важно не менять для локальной БД в Compose:

- `DB_HOST=db` — это имя сервиса PostgreSQL внутри Docker-сети;
- `DB_PORT=5432` — внутренний порт PostgreSQL;
- `DB_DATABASE=fkn`, `DB_USERNAME=fkn` — значения по умолчанию;
- `APP_ENV=production`, `APP_DEBUG=false` — на публичном сервере debug должен быть выключен.

Файл `.env` **не попадает в Docker-образ**: он исключён в `.dockerignore`. Compose читает его при запуске контейнеров.

### Если база уже создавалась

Если том `pgdata` уже существует, изменение `DB_PASSWORD`, `DB_DATABASE` или `DB_USERNAME` в `.env` само по себе не изменит пользователя/базу внутри PostgreSQL. Для чистого стенда:

```bash
docker compose down -v
```

Команда удалит контейнеры **вместе с данными БД**. Если данные нужны, сначала сделайте резервную копию, а пароль меняйте внутри PostgreSQL через `ALTER USER`.

## 4. Запуск

```bash
docker compose config --quiet
docker compose up -d --build
```

Первый запуск занимает несколько минут: собирается образ, запускается PostgreSQL, затем `app` выполняет миграции и сиды.

Проверить состояние:

```bash
docker compose ps
docker compose logs -f app
docker compose logs -f db
```

Оба сервиса должны быть `Up`, у `db` — статус `healthy`. Если сайт сразу отдаёт `502`, подождите несколько секунд, пока `app` завершит миграции.

Проверить приложение с сервера:

```bash
curl -I http://127.0.0.1/
```

Снаружи откройте:

```text
http://<IP_СЕРВЕРА>/
```

Если изменили `SHOP_PORT`, добавьте порт в URL.

## 5. Обновление приложения

```bash
git pull
docker compose up -d --build
```

Данные PostgreSQL сохраняются в томе `pgdata`.

После первого успешного запуска можно отключить автоматические миграции и сиды, чтобы ускорить старт:

```env
DB_INIT=0
```

Затем:

```bash
docker compose up -d
```

Если позже появились новые миграции, временно верните `DB_INIT=1` и перезапустите `app`.

## 6. Остановка и удаление

Остановить контейнеры, сохранив базу:

```bash
docker compose down
```

Остановить и удалить контейнеры вместе с томом базы:

```bash
docker compose down -v
```

## 7. Доступ к PostgreSQL

По умолчанию в примере выше PostgreSQL слушает только `127.0.0.1` на сервере. Это безопасный вариант. Подключиться к нему можно через SSH-туннель:

```bash
ssh -L 5432:127.0.0.1:5432 yandex-cloud@<IP_СЕРВЕРА>
```

Затем на своей машине:

```bash
psql -h 127.0.0.1 -p 5432 -U fkn -d fkn
```

Если нужен прямой доступ снаружи, измените:

```env
DB_BIND_IP=0.0.0.0
DB_EXPOSE_PORT=5432
```

и откройте порт в security group/firewall только для своих IP. Не оставляйте PostgreSQL с паролем по умолчанию открытым в интернет.

## 8. Резервная копия БД

```bash
docker compose exec -T db pg_dump -U fkn -d fkn > backup-$(date +%F).sql
```

Восстановление:

```bash
cat backup-YYYY-MM-DD.sql | docker compose exec -T db psql -U fkn -d fkn
```

## Возможные проблемы

- **`permission denied` при работе с Docker** — пользователь не в группе `docker` или не переподключился после `usermod`.
- **Порт 80 занят** — укажите `SHOP_PORT=8080` в `.env`, откройте 8080 в security group и запустите `docker compose up -d`.
- **Сайт не открывается снаружи** — проверьте входящее правило TCP 80/8080 в security group облака и firewall сервера.
- **`Database initialization failed after N attempts`** — проверьте `docker compose logs db`, что контейнер `db` стал `healthy`, и что `DB_PASSWORD` в `.env` совпадает с паролем, с которым создавалась база.
- **`APP_KEY environment variable is required`** — в `.env` не задан `APP_KEY`; сгенерируйте его командой выше.
- **Изменения в `.env` не применились** — пересоздайте контейнеры:

  ```bash
  docker compose up -d --force-recreate
  ```

- **Нужно посмотреть ошибки Laravel** — `docker compose logs -f app`.

---

# Вариант 2. Yandex Serverless Containers

В Serverless Containers используется **только контейнер приложения**. PostgreSQL выносится в Yandex Managed Service for PostgreSQL.

Важно: **файл `.env` в этом варианте не используется**. Он исключён из Docker-образа, а все параметры передаются переменными окружения ревизии контейнера (или секретами Lockbox).

## 1. Сборка и push образа

```bash
REGISTRY_ID=<ID_РЕЕСТРА>
IMAGE=cr.yandex/$REGISTRY_ID/fkn:latest

docker buildx build \
  --platform linux/amd64 \
  --provenance=false \
  --sbom=false \
  --output type=docker \
  -f docker/Dockerfile \
  -t "$IMAGE" \
  .

docker push "$IMAGE"
```

Для авторизации Docker в Container Registry:

```bash
yc container registry configure-docker
```

`docker push` выполняйте **без `sudo`**: credential helper `yc` настраивается в домашнем каталоге пользователя, а не в `/root`.

## 2. Managed PostgreSQL

1. Создайте кластер Managed Service for PostgreSQL.
2. Создайте базу `fkn` и пользователя `fkn`.
3. Возьмите FQDN хоста-мастера.
4. Для подключения из Serverless Containers используйте порт `6432` (пулер Odyssey) и `DB_SSLMODE=require`.
5. Если контейнер работает в VPC, разрешите входящий TCP `6432` из `198.19.0.0/16` в группе безопасности кластера.

## 3. Переменные ревизии

Пример переменных для ревизии:

```env
APP_NAME=Tiho
APP_ENV=production
APP_DEBUG=false
APP_KEY=base64:СГЕНЕРИРОВАННЫЙ_КЛЮЧ
APP_URL=https://<CONTAINER_ID>.containers.yandexcloud.net

DB_CONNECTION=pgsql
DB_HOST=<FQDN_ХОСТА_MANAGED_POSTGRESQL>
DB_PORT=6432
DB_DATABASE=fkn
DB_USERNAME=fkn
DB_PASSWORD=<ПАРОЛЬ>
DB_SSLMODE=require

SESSION_DRIVER=cookie
CACHE_STORE=database
QUEUE_CONNECTION=sync
LOG_CHANNEL=stderr
VIEW_COMPILED_PATH=/tmp/views
DB_INIT=1
```

`PORT` вручную задавать не нужно: его выставляет платформа Serverless Containers.

Сервисному аккаунту, который указан в ревизии, нужна роль `container-registry.images.puller` на реестр или каталог, чтобы скачать образ.

После первого успешного запуска миграций и сидов можно поставить `DB_INIT=0`, чтобы не выполнять инициализацию при каждом холодном старте.

## 4. Публичный доступ и логи

```bash
yc serverless container allow-unauthenticated-invoke fkn
```

Проверка:

```bash
curl -I https://<CONTAINER_ID>.containers.yandexcloud.net
```

Логи удобнее смотреть в консоли: **Serverless Containers → контейнер → Логи**, либо через Cloud Logging:

```bash
yc logging read --resource-ids=<CONTAINER_ID> --since 1h
```

Если при холодном старте возвращается `504`, увеличьте `--execution-timeout` у ревизии.

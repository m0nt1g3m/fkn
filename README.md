# Тихий — интернет-магазин (Laravel + PostgreSQL + Nginx + Docker)

Проект запускается в трёх контейнерах:

- `nginx` — веб-сервер, принимает запросы на порту **80** и проксирует PHP в `php:9000`;
- `php` — PHP 8.4 FPM с приложением Laravel; при старте автоматически выполняет миграции и заполняет каталог товарами;
- `db` — PostgreSQL 16 с данными в томе `pgdata`.

## Требования

- Сервер на Linux с выделенным (белым) IP-адресом;
- установленные Docker и Docker Compose;
- открытый входящий TCP-порт **80** (в firewall и/или security group облака).

Установка Docker (Debian/Ubuntu/Astra Linux):

```bash
sudo apt update
sudo apt install -y docker.io docker-compose curl git
sudo systemctl enable --now docker
```

## Запуск

```bash
git clone https://github.com/MaksHramov/fkn.git
cd fkn
sudo docker compose up -d --build
```

Если используется старая версия `docker-compose`:

```bash
sudo docker-compose -f compose.yaml up -d --build
```

После запуска сайт доступен в браузере по адресу:

```
http://<БЕЛЫЙ_IP_СЕРВЕРА>/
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
sudo docker compose logs -f php
sudo docker compose logs -f nginx
```

Все три сервиса (`db`, `php`, `nginx`) должны быть в статусе `Up` (у `php` и `db` — `healthy`). Если сайт сразу после старта отдаёт 502, подождите несколько секунд: PHP выполняет миграции и сиды, Nginx начнёт обслуживать запросы после готовности PHP.

Проверить приложение из консоли сервера:

```bash
curl -I http://127.0.0.1/
```

Снаружи сайт должен открываться по `http://<БЕЛЫЙ_IP_СЕРВЕРА>/`.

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
- **Сайт не открывается снаружи**: проверьте, что порт 80 открыт в firewall/security group и контейнер `nginx` слушает `0.0.0.0:80` (`sudo docker compose ps`).
- **Ошибка подключения к БД**: убедитесь, что контейнер `db` стал `healthy` (`sudo docker compose logs db`).
- **Нужно посмотреть ошибки Laravel**: `sudo docker compose logs php`.

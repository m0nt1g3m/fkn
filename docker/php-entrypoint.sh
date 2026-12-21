#!/bin/sh
set -eu

: "${APP_KEY:?APP_KEY environment variable is required}"
: "${DB_HOST:?DB_HOST environment variable is required}"

echo "Entrypoint running as uid=$(id -u) gid=$(id -g)" >&2

# Blade compiled views must not live in /tmp in Serverless sandbox environments.
export VIEW_COMPILED_PATH=/var/www/html/storage/framework/views

# Права на storage — только если мы root
if [ "$(id -u)" = "0" ]; then
    mkdir -p "$VIEW_COMPILED_PATH"
    chown -R www-data:www-data /var/www/html/storage /var/www/html/bootstrap/cache 2>/dev/null || true
fi

if [ "${DB_INIT:-1}" = "1" ]; then
    attempts="${DB_CONNECT_ATTEMPTS:-10}"
    i=1
    while ! /usr/local/bin/php /var/www/html/artisan migrate --force; do
        if [ "$i" -ge "$attempts" ]; then
            echo "DB init failed after $attempts attempts" >&2
            exit 1
        fi
        i=$((i + 1))
        echo "DB not ready, retry $i/$attempts..." >&2
        sleep 2
    done
    [ "${DB_SEED:-1}" = "1" ] && /usr/local/bin/php /var/www/html/artisan db:seed --force || true
fi

# Режим Compose/VPS — только php-fpm
if [ -z "${PORT:-}" ]; then
    exec php-fpm -F
fi

# Режим Serverless — nginx + php-fpm на $PORT
case "$PORT" in
    ''|*[!0-9]*) echo "PORT must be numeric, got: $PORT" >&2; exit 1 ;;
esac

sed -e "s/__PORT__/${PORT}/g" \
    -e "s/__FASTCGI__/127.0.0.1:9000/g" \
    /etc/nginx/templates/default.conf.template > /etc/nginx/conf.d/default.conf

php-fpm -D

i=0
while ! php -r 'exit(@fsockopen("127.0.0.1", 9000) ? 0 : 1);' 2>/dev/null; do
    i=$((i + 1))
    [ "$i" -ge 50 ] && { echo "php-fpm not listening on 9000" >&2; exit 1; }
    sleep 0.1
done

exec nginx -g "daemon off;"
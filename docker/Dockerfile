FROM php:8.4-fpm-bookworm

# Явно работаем от root
USER root

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        libpq-dev libzip-dev unzip nginx \
    && docker-php-ext-install pdo_pgsql opcache \
    && rm -rf /var/lib/apt/lists/* \
    && rm -f /etc/nginx/sites-enabled/default \
    && ln -sf /dev/stdout /var/log/nginx/access.log \
    && ln -sf /dev/stderr /var/log/nginx/error.log

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

WORKDIR /var/www/html

COPY composer.json composer.lock ./
RUN composer install --no-dev --prefer-dist --no-interaction --no-progress --no-scripts --optimize-autoloader

COPY . ./
RUN composer dump-autoload --optimize --no-dev \
    && mkdir -p storage/framework/cache/data storage/framework/sessions storage/framework/views storage/logs bootstrap/cache /etc/nginx/templates \
    && chown -R www-data:www-data storage bootstrap/cache

COPY docker/nginx.serverless.conf /etc/nginx/templates/default.conf.template
COPY --chmod=0755 docker/php-entrypoint.sh /usr/local/bin/fkn-entrypoint

# Права для sandbox-пользователя на случай, если среда всё же не даст root
RUN chmod -R o+rx /usr/local/bin /usr/sbin /sbin /usr/bin /etc/nginx /var/www 2>/dev/null || true

EXPOSE 8080 9000

# Явно root — переопределяет любые USER из базового образа
USER root

ENTRYPOINT ["/usr/local/bin/fkn-entrypoint"]
CMD []
STOPSIGNAL SIGTERM
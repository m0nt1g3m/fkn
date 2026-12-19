#!/bin/sh
set -eu

PORT="${PORT:-8080}"
case "$PORT" in
    ''|*[!0-9]*)
        echo "PORT must be numeric, got: $PORT" >&2
        exit 1
        ;;
esac

: "${APP_KEY:?APP_KEY environment variable is required}"
: "${DB_HOST:?DB_HOST environment variable is required}"

sed "s/__PORT__/${PORT}/g" /etc/nginx/fkn-site.conf.template > /etc/nginx/conf.d/default.conf

compiled_view_path="${VIEW_COMPILED_PATH:-/var/www/html/storage/framework/views}"
mkdir -p "$compiled_view_path"
chown -R www-data:www-data "$compiled_view_path"

run_db_init() {
    php <<'PHP'
<?php
require '/var/www/html/vendor/autoload.php';
$app = require '/var/www/html/bootstrap/app.php';
$kernel = $app->make(Illuminate\Contracts\Console\Kernel::class);
$kernel->bootstrap();

$migrate = getenv('DB_MIGRATE') !== '0';
$seed = getenv('DB_SEED') !== '0';
if (! $migrate && ! $seed) {
    exit(0);
}

$lockKey = 728394651;
$status = 0;
$output = '';
$error = null;
$pdo = null;
$locked = false;

try {
    $pdo = Illuminate\Support\Facades\DB::connection()->getPdo();
    if ($pdo->getAttribute(PDO::ATTR_DRIVER_NAME) === 'pgsql') {
        $pdo->query('SELECT pg_advisory_lock(' . $lockKey . ')');
        $locked = true;
    }
    if ($migrate) {
        $status = (int) $kernel->call('migrate', ['--force' => true]);
        $output .= $kernel->output();
    }
    if ($seed && $status === 0) {
        $status = (int) $kernel->call('db:seed', ['--force' => true]);
        $output .= $kernel->output();
    }
} catch (Throwable $e) {
    $error = $e;
} finally {
    if ($locked && $pdo instanceof PDO) {
        try {
            $pdo->query('SELECT pg_advisory_unlock(' . $lockKey . ')');
        } catch (Throwable) {
        }
    }
}

if ($output !== '') {
    fwrite(STDERR, $output);
}
if ($error !== null) {
    fwrite(STDERR, 'Database initialization failed: ' . $error->getMessage() . PHP_EOL);
    exit(1);
}
exit($status);
PHP
}

if [ "${DB_INIT:-1}" = "1" ]; then
    attempts="${DB_CONNECT_ATTEMPTS:-10}"
    i=1
    while ! run_db_init; do
        if [ "$i" -ge "$attempts" ]; then
            echo "Database initialization failed after $attempts attempts" >&2
            exit 1
        fi
        i=$((i + 1))
        echo "Database is not ready, retry $i/$attempts..." >&2
        sleep 2
    done
fi

php-fpm &
i=0
while ! php -r 'exit(@fsockopen("127.0.0.1", 9000) ? 0 : 1);'; do
    i=$((i + 1))
    [ "$i" -ge 50 ] && break
    sleep 0.1
done

exec nginx -g 'daemon off;'

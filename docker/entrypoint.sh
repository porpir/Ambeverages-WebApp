#!/bin/sh
set -e

PORT="${PORT:-80}"

echo "Configuring Nginx to listen on port ${PORT}..."
sed -i "s/PORT_PLACEHOLDER/${PORT}/g" /etc/nginx/http.d/default.conf

# Generate temporary APP_KEY in memory if not provided via runtime env
if [ -z "$APP_KEY" ]; then
    echo "Warning: APP_KEY is empty. Generating temporary application key..."
    export APP_KEY=$(php artisan key:generate --show)
fi

# Ensure storage permissions remain valid when Docker volumes are mounted
chown -R www-data:www-data /var/www/html/storage /var/www/html/bootstrap/cache
chmod -R 775 /var/www/html/storage /var/www/html/bootstrap/cache

# Ensure storage symbolic link exists
php artisan storage:link --force || true

# Prepare SQLite if DB_CONNECTION is sqlite (or not set)
DB_CONN="${DB_CONNECTION:-sqlite}"
if [ "$DB_CONN" = "sqlite" ]; then
    mkdir -p /var/www/html/database
    if [ ! -f /var/www/html/database/database.sqlite ]; then
        touch /var/www/html/database/database.sqlite
    fi
    chown -R www-data:www-data /var/www/html/database
    chmod -R 775 /var/www/html/database
fi

# Run database migrations automatically
echo "Running database migrations..."
php artisan migrate --force

# Run seeders safely (won't crash on container recreate if data already exists)
if [ "${AUTO_SEED:-true}" = "true" ]; then
    echo "Running database seeders..."
    php artisan db:seed --force || true
fi

# Optimize Laravel cache
echo "Caching configuration, routes, and views..."
php artisan config:cache
php artisan route:cache
php artisan view:cache

echo "Ambeverages service is ready! Starting web server on port ${PORT}..."

# Start PHP-FPM in background
php-fpm -D

# Start Nginx in foreground
exec nginx -g "daemon off;"
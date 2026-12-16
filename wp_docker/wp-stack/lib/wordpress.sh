#!/usr/bin/env bash
# Формуємо конфігурацію сайта, його файли керування та запуск WordPress.

# Записує .env інсталяції: єдине джерело даних для Compose, скриптів і healthcheck.
# Файл містить секрети, тому створюється з правами 0600 і ніколи не комітиться.
write_site_env() {
    local update_password=false
    [[ -z "$WP_PASSWORD_OVERRIDE" ]] || update_password=true
    umask 077
    # Лапки — лише для тексту, пошти, секретів і списків; решта значень валідована.
    cat > "$INSTALL_DIR/.env" <<EOF
# --- Ідентичність і режим ---
COMPOSE_PROJECT_NAME=${PROJECT_NAME}
COMPOSE_PROFILES=${COMPOSE_PROFILES}
DEPLOY_MODE=${MODE}
DEPLOY_VARIANT=${DEPLOY_VARIANT}
SITE_DOMAIN=${DOMAIN}
LAN_DOMAIN=${LAN_DOMAIN}
PUBLIC_DOMAIN=${PUBLIC_DOMAIN}
SITE_URL=$(site_url)
SITE_TITLE=$(dotenv_value "$SITE_TITLE")
ADMIN_USER=${ADMIN_USER}
ADMIN_EMAIL=$(dotenv_value "$ADMIN_EMAIL")

# --- Образи сервісів ---
WORDPRESS_IMAGE=${WORDPRESS_IMAGE}
WPCLI_IMAGE=${WPCLI_IMAGE}
NGINX_IMAGE=${NGINX_IMAGE}
MYSQL_IMAGE=${MYSQL_IMAGE}
TRAEFIK_IMAGE=${TRAEFIK_IMAGE}
REDIS_IMAGE=${REDIS_IMAGE}
# --- База даних і секрети ---
MYSQL_DATABASE=${MYSQL_DATABASE}
MYSQL_USER=${MYSQL_USER}
MYSQL_PASSWORD=$(dotenv_value "$MYSQL_PASSWORD")
MYSQL_ROOT_PASSWORD=$(dotenv_value "$MYSQL_ROOT_PASSWORD")
WP_ADMIN_PASSWORD=$(dotenv_value "$WP_ADMIN_PASSWORD")
REDIS_PASSWORD=$(dotenv_value "$REDIS_PASSWORD")
WORDPRESS_DB_HOST=db
WORDPRESS_REDIS_HOST=${WORDPRESS_REDIS_HOST}
WORDPRESS_REDIS_PASSWORD=$(dotenv_value "$REDIS_PASSWORD")
# --- Режимні прапорці, TLS і ліміти ---
ENABLE_REDIS=${ENABLE_REDIS}
ENABLE_HSTS=${ENABLE_HSTS}
ACME_EMAIL=$(dotenv_value "$EMAIL")
ACME_STAGING=${ACME_STAGING}
PHP_MEMORY_LIMIT=${PHP_MEMORY_LIMIT}
UPLOAD_LIMIT=${UPLOAD_LIMIT}
POST_MAX_SIZE=${POST_MAX_SIZE}
MAX_EXECUTION_TIME=${MAX_EXECUTION_TIME}
MAX_INPUT_VARS=${MAX_INPUT_VARS}
DB_MEMORY_LIMIT=${DB_MEMORY_LIMIT}
WP_MEMORY_LIMIT=${WP_MEMORY_LIMIT}
WPCLI_MEMORY_LIMIT=${WPCLI_MEMORY_LIMIT}
NGINX_MEMORY_LIMIT=${NGINX_MEMORY_LIMIT}
TRAEFIK_MEMORY_LIMIT=${TRAEFIK_MEMORY_LIMIT}
REDIS_MEMORY_LIMIT=${REDIS_MEMORY_LIMIT}
REDIS_MAXMEMORY=${REDIS_MAXMEMORY}
PIDS_LIMIT=${PIDS_LIMIT}
DB_PIDS_LIMIT=${DB_PIDS_LIMIT}
FRONTEND_SUBNET=${FRONTEND_SUBNET}
PROXY_NETWORK=${PROXY_NETWORK}
PROXY_SUBNET=${PROXY_SUBNET}
SECURE_COOKIE=${SECURE_COOKIE}

# --- Початкове наповнення WordPress ---
WORDPRESS_LANG_INSTALL=$(dotenv_value "$WORDPRESS_LANG_INSTALL")
WORDPRESS_THEMES_INSTALL=$(dotenv_value "$WORDPRESS_THEMES_INSTALL")
WORDPRESS_THEMES_ACTIVATE=$(dotenv_value "$WORDPRESS_THEMES_ACTIVATE")
WORDPRESS_PLUGINS_INSTALL=$(dotenv_value "$WORDPRESS_PLUGINS_INSTALL")
INSTALL_FORCE=${FORCE}
INSTALL_UPDATE_ADMIN_PASSWORD=${update_password}
NGINX_HOST_PORT=${NGINX_HOST_PORT}
BACKUP_RETENTION_DAYS=${BACKUP_RETENTION_DAYS}
BACKUP_INCLUDE_FILES=${BACKUP_INCLUDE_FILES}
EOF
    chmod 0600 "$INSTALL_DIR/.env"
}

# Підставляємо значення у шаблон без eval і без ризику для спецсимволів.
# Використовуємо параметричну підстановку Bash, а не sed: значення можуть містити /, &, |
# або лапки, які зламали б регулярний вираз.
render_template() {
    local source_file="$1" target_file="$2" line
    [[ -f "$source_file" ]] || die "Не знайдено шаблон: $source_file"
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line//\$\{UPLOAD_LIMIT\}/$UPLOAD_LIMIT}"
        line="${line//\$\{POST_MAX_SIZE\}/$POST_MAX_SIZE}"
        line="${line//\$\{PHP_MEMORY_LIMIT\}/$PHP_MEMORY_LIMIT}"
        line="${line//\$\{MAX_EXECUTION_TIME\}/$MAX_EXECUTION_TIME}"
        line="${line//\$\{MAX_INPUT_VARS\}/$MAX_INPUT_VARS}"
        line="${line//\$\{SECURE_COOKIE\}/$SECURE_COOKIE}"
        line="${line//\$\{HSTS_HEADER\}/${HSTS_HEADER:-}}"
        line="${line//\$\{FRONTEND_SUBNET\}/$FRONTEND_SUBNET}"
        line="${line//\$\{PROXY_SUBNET\}/$PROXY_SUBNET}"
        line="${line//\$\{PROXY_NETWORK\}/$PROXY_NETWORK}"
        line="${line//\$\{NGINX_HOST_PORT\}/$NGINX_HOST_PORT}"
        line="${line//\$\{PROJECT_NAME\}/$PROJECT_NAME}"
        line="${line//\$\{DOMAIN\}/$DOMAIN}"
        line="${line//\$\{EMAIL\}/$EMAIL}"
        line="${line//\$\{ACME_EMAIL\}/$EMAIL}"
        line="${line//\$\{TRAEFIK_NETWORK\}/${TRAEFIK_NETWORK:-}}"
        line="${line//\$\{ACME_CA_SERVER\}/${ACME_CA_SERVER:-}}"
        line="${line//\$\{ACME_STAGING_COMMAND\}/${ACME_STAGING_COMMAND:-}}"
        printf '%s\n' "$line"
    done < "$source_file" > "$target_file"
}

# Копіює спільні шаблони та рендерить режимні файли в каталог інсталяції.
# HSTS додається лише для Internet; real-ip залежить від наявності Traefik.
render_site_files() {
    HSTS_HEADER=""
    if [[ "$MODE" == internet && "$ENABLE_HSTS" == true ]]; then
        HSTS_HEADER='add_header Strict-Transport-Security "max-age=31536000" always;'
    fi

    render_template "$ROOT/templates/base/compose.yml" "$INSTALL_DIR/compose.yml"
    render_template "$ROOT/templates/base/nginx/default.conf" "$INSTALL_DIR/config/nginx/default.conf"
    render_template "$ROOT/templates/base/nginx/security-headers.conf" "$INSTALL_DIR/config/nginx/security-headers.conf"
    render_template "$ROOT/templates/variants/${DEPLOY_VARIANT}/nginx/real-ip.conf" "$INSTALL_DIR/config/nginx/real-ip.conf"
    render_template "$ROOT/templates/base/php/custom.ini" "$INSTALL_DIR/config/php/custom.ini"
    install -m 0644 "$ROOT/templates/base/php/fpm-ping.conf" "$INSTALL_DIR/config/php/fpm-ping.conf"
    install -m 0644 "$ROOT/templates/base/README-site.md" "$INSTALL_DIR/README.md"
    install -m 0644 "$ROOT/templates/base/Makefile" "$INSTALL_DIR/Makefile"
    install -m 0755 "$ROOT/templates/base/scripts/backup.sh" "$INSTALL_DIR/scripts/backup.sh"
    install -m 0755 "$ROOT/templates/base/scripts/restore.sh" "$INSTALL_DIR/scripts/restore.sh"
    install -m 0755 "$ROOT/templates/base/scripts/healthcheck.sh" "$INSTALL_DIR/scripts/healthcheck.sh"
    install -m 0755 "$ROOT/templates/base/scripts/logrotate-nginx.sh" "$INSTALL_DIR/scripts/logrotate-nginx.sh"
    install -m 0755 "$ROOT/templates/base/scripts/wp-install.sh" "$INSTALL_DIR/scripts/wp-install.sh"
}

# Додає до базового compose рівно один режимний override.
# LAN публікує порт, Internet-власний додає Traefik, Internet-центральний — зовнішню мережу.
write_site_compose_override() {
    ACME_STAGING_COMMAND=""
    if [[ "$ACME_STAGING" == true ]]; then
        ACME_STAGING_COMMAND='      - --certificatesresolvers.letsencrypt.acme.caserver=https://acme-staging-v02.api.letsencrypt.org/directory'
    fi
    render_template "$ROOT/templates/variants/${DEPLOY_VARIANT}/compose.override.yml" "$INSTALL_DIR/compose.override.yml"
}

# Повний цикл генерації файлів сайта: .env → шаблони → Traefik → compose override.
# Функція нічого не запускає, тому її можна безпечно викликати з --no-start.
write_site_files() {
    write_site_env
    render_site_files
    if [[ "$DEPLOY_VARIANT" == internet-own-traefik ]]; then
        write_traefik_static_config "$INSTALL_DIR/config/traefik/traefik.yml" "${PROJECT_NAME}_frontend"
    fi
    write_site_compose_override
    cat > "$INSTALL_DIR/.gitignore" <<'EOF'
.env
.env.proxy
data/
backups/
logs/
letsencrypt/
EOF
    # Файли конфігурації мають бути читабельними для контейнерів, але не для сторонніх.
    if [[ -f "$INSTALL_DIR/config/traefik/traefik.yml" ]]; then
        chmod 0644 "$INSTALL_DIR/compose.yml" "$INSTALL_DIR/compose.override.yml" \
            "$INSTALL_DIR/config/nginx/default.conf" "$INSTALL_DIR/config/nginx/security-headers.conf" \
            "$INSTALL_DIR/config/nginx/real-ip.conf" "$INSTALL_DIR/config/php/custom.ini" \
            "$INSTALL_DIR/config/php/fpm-ping.conf" "$INSTALL_DIR/config/traefik/traefik.yml"
    else
        chmod 0644 "$INSTALL_DIR/compose.yml" "$INSTALL_DIR/compose.override.yml" \
            "$INSTALL_DIR/config/nginx/default.conf" "$INSTALL_DIR/config/nginx/security-headers.conf" \
            "$INSTALL_DIR/config/nginx/real-ip.conf" "$INSTALL_DIR/config/php/custom.ini" \
            "$INSTALL_DIR/config/php/fpm-ping.conf"
    fi
    fix_site_ownership
}

# Запускає стек і, якщо потрібно, виконує початкове налаштування WordPress.
# Для central proxy сайт не запускає власний Traefik.
start_site() {
    # nginx -t ловить синтаксичні помилки до появи контейнерів.
    check_nginx_config
    # --wait у compose чекає healthcheck; після нього безпечно запускати WP-CLI.
    compose_up_wait "$INSTALL_DIR"
    (cd "$INSTALL_DIR" && docker compose --profile tools run --rm --no-deps wpcli bash /scripts/wp-install.sh)
}

#!/usr/bin/env bash
# Спільні повідомлення та перевірки для модулів інсталятора.
# shellcheck disable=SC2034

# Виводимо повідомлення з рівнем важливості.
# --- Повідомлення та завершення ---
log() { printf '[%s] %s\n' "$1" "$2"; }

# Завершуємо роботу зі зрозумілим повідомленням про помилку.
die() { log ПОМИЛКА "$1" >&2; exit 1; }

# Перевіряємо безпечний slug сайта або Compose-проєкту.
valid_slug() { [[ "$1" =~ ^[a-z0-9][a-z0-9_-]*$ ]]; }

# Перевіряємо доменне ім'я без URL-схеми та шляху.
# --- Валідація значень ---
valid_domain() {
    [[ "$1" =~ ^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$ ]]
}

# Перевіряємо базовий формат адреси електронної пошти.
valid_email() { [[ "$1" =~ ^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$ ]]; }

# Екрануємо рядкове значення для Docker Compose dotenv.
# Екранує значення для .env: пробіли, лапки, $ і зворотні лапки не ламають source.
dotenv_value() {
    local value="$1"
    value="${value//\\/\\\\}"
    value="${value//\"/\\\"}"
    value="${value//\$/\\$}"
    value="${value//\`/\\\`}"
    value="${value//$'\n'/}"
    value="${value//$'\r'/}"
    printf '"%s"' "$value"
}

# Ключі, які бачив load_config; потрібні для перевірки повноти конфігу.
declare -gA CONFIG_KEYS_SEEN=()
CONFIG_FILE=""

# Читаємо значення конфігурації як дані, не виконуючи файл як shell-код.
load_config() {
    local file="$1" line key value
    [[ -f "$file" ]] || die "Файл конфігурації не знайдено: $file"
    CONFIG_FILE="$file"
    CONFIG_KEYS_SEEN=()
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "$line" || "$line" == \#* ]] && continue
        [[ "$line" == *=* ]] || die "Некоректний рядок у конфігурації $file"
        key="${line%%=*}"
        value="${line#*=}"
        [[ "$key" =~ ^[A-Z][A-Z0-9_]*$ ]] || die "Некоректне ім'я параметра в $file: $key"
        case "$key" in
            PROJECT_PREFIX|PROJECT_NAME|WORDPRESS_IMAGE|WPCLI_IMAGE|NGINX_IMAGE|MYSQL_IMAGE|TRAEFIK_IMAGE|REDIS_IMAGE|MYSQL_DATABASE|MYSQL_USER|NGINX_HOST_PORT|PHP_MEMORY_LIMIT|UPLOAD_LIMIT|POST_MAX_SIZE|MAX_EXECUTION_TIME|MAX_INPUT_VARS|DB_MEMORY_LIMIT|WP_MEMORY_LIMIT|WPCLI_MEMORY_LIMIT|PIDS_LIMIT|DB_PIDS_LIMIT|NGINX_MEMORY_LIMIT|TRAEFIK_MEMORY_LIMIT|REDIS_MEMORY_LIMIT|REDIS_MAXMEMORY|BACKUP_RETENTION_DAYS|BACKUP_INCLUDE_FILES|FRONTEND_SUBNET|PROXY_NETWORK|PROXY_SUBNET|LAN_DOMAIN|PUBLIC_DOMAIN|ENABLE_HSTS|ACME_EMAIL|SITE_TITLE|ADMIN_USER|ADMIN_EMAIL|ENABLE_REDIS|ENABLE_CRON|ENABLE_FAIL2BAN|SSH_PORT|WORDPRESS_LANG_INSTALL|WORDPRESS_THEMES_INSTALL|WORDPRESS_THEMES_ACTIVATE|WORDPRESS_PLUGINS_INSTALL|INSTALL_DIR)
                printf -v "$key" '%s' "$value"
                CONFIG_KEYS_SEEN["$key"]=1
                ;;
            *) die "Невідомий ключ '$key' у конфігурації $file" ;;
        esac
    done < "$file"
    return 0
}

# Читаємо значення dotenv за точним ключем, не виконуючи вміст файла.
# Читає одне значення з .env без виконання файлу; порожній рядок означає "не знайдено".
read_env_value() {
    local file="$1" key="$2" line value
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" == "$key="* ]] || continue
        value="${line#*=}"
        if [[ "$value" == \"*\" ]]; then
            value="${value:1:${#value}-2}"
            value="${value//\\\"/\"}"
            value="${value//\\\\/\\}"
            value="${value//\\\$/\$}"
        fi
        printf '%s' "$value"
        return 0
    done < "$file"
    return 0
}

# Публічна адреса сайта: у LAN нестандартний порт входить до URL.
# Формує публічну адресу сайта; схема залежить від режиму, а не від ручного поля.
site_url() {
    local url="${PUBLIC_SCHEME}://${DOMAIN}"
    if [[ "$MODE" == lan && -n "$NGINX_HOST_PORT" && "$NGINX_HOST_PORT" != 80 ]]; then
        url+=":${NGINX_HOST_PORT}"
    fi
    printf '%s' "$url"
}

# Перевіряємо, чи порт уже зайнятий на хості (якщо доступна команда ss).
# Перевіряє, чи порт уже зайнятий (ss, netstat або /proc), не потребуючи root.
port_in_use() {
    local port="$1"
    command -v ss >/dev/null 2>&1 || return 1
    ss -H -ltn "sport = :${port}" 2>/dev/null | grep -q .
}

# Після запуску через sudo повертаємо файли сайта користувачу, який викликав sudo.
# Повертає власнику каталогу файли, створені під sudo, щоб їх можна було редагувати без root.
fix_site_ownership() {
    [[ "$EUID" -eq 0 && -n "${SUDO_USER:-}" ]] || return 0
    local group
    group="$(id -gn "$SUDO_USER")"
    chown -R -- "$SUDO_USER:$group" "$INSTALL_DIR"
}

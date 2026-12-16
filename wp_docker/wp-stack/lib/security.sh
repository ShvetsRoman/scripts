#!/usr/bin/env bash
# Перевіряємо безпечність налаштувань і параметрів розгортання.
# shellcheck disable=SC2034

# --- Самодостатній конфіг ---

# Повний перелік ключів, які зобов'язаний містити кожен конфіг сайту.
# Якщо додаєте новий параметр у шаблон, додайте його і сюди, і в templates.conf.
REQUIRED_CONFIG_KEYS=(
    PROJECT_PREFIX PROJECT_NAME WORDPRESS_IMAGE WPCLI_IMAGE NGINX_IMAGE MYSQL_IMAGE
    TRAEFIK_IMAGE REDIS_IMAGE MYSQL_DATABASE MYSQL_USER NGINX_HOST_PORT
    PHP_MEMORY_LIMIT UPLOAD_LIMIT POST_MAX_SIZE MAX_EXECUTION_TIME MAX_INPUT_VARS
    DB_MEMORY_LIMIT WP_MEMORY_LIMIT WPCLI_MEMORY_LIMIT NGINX_MEMORY_LIMIT
    TRAEFIK_MEMORY_LIMIT REDIS_MEMORY_LIMIT REDIS_MAXMEMORY PIDS_LIMIT DB_PIDS_LIMIT
    BACKUP_RETENTION_DAYS BACKUP_INCLUDE_FILES FRONTEND_SUBNET PROXY_NETWORK PROXY_SUBNET
    LAN_DOMAIN PUBLIC_DOMAIN ACME_EMAIL SITE_TITLE ADMIN_USER ADMIN_EMAIL
    ENABLE_REDIS ENABLE_CRON ENABLE_FAIL2BAN ENABLE_HSTS SSH_PORT
    WORDPRESS_LANG_INSTALL WORDPRESS_THEMES_INSTALL WORDPRESS_THEMES_ACTIVATE
    WORDPRESS_PLUGINS_INSTALL
)

# Перевіряємо, що конфіг не покладається на приховані defaults.
validate_required_config_keys() {
    local key
    for key in "${REQUIRED_CONFIG_KEYS[@]}"; do
        [[ "${CONFIG_KEYS_SEEN[$key]:-0}" == 1 ]] ||
            die "У конфігу $CONFIG_FILE відсутній обов'язковий ключ: $key"
    done
}

# Завантажує єдиний самодостатній конфіг сайту й застосовує CLI.
# Тут немає defaults чи профілів: обов'язкові ключі мають бути в конфігу,
# а INSTALL_DIR не обов'язковий і залишається за замовчуванням ~/<site>.
# Наприкінці обчислюються похідні значення: домен, схема, cookie, варіант і TLS.
load_configuration() {
    local install_dir_cli="${INSTALL_DIR:-}"
    [[ "$MODE" == lan || "$MODE" == internet ]] || { usage >&2; die "Обов'язково вкажіть --mode lan або --mode internet"; }
    valid_slug "$SITE" || die "Некоректне ім'я сайту: $SITE"

    load_config "$ROOT/configs/sites/${SITE}.conf"
    validate_required_config_keys

    # --dir має пріоритет над значенням INSTALL_DIR у конфігу сайту.
    if [[ -n "$install_dir_cli" ]]; then
        INSTALL_DIR="$install_dir_cli"
    fi


    [[ "${WP_PASSWORD_STDIN_REQUESTED:-false}" != true || -n "$WP_PASSWORD_OVERRIDE" ]] || die "Пароль зі stdin не може бути порожнім"
    [[ "$REDIS_CLI" != true ]] || ENABLE_REDIS=true
    [[ "$CRON_CLI" != true ]] || ENABLE_CRON=true
    [[ "$FAIL2BAN_CLI" != true ]] || ENABLE_FAIL2BAN=true
    [[ "$FIREWALL_CLI" != true ]] || MANAGE_FIREWALL=true
    [[ -z "$SSH_PORT_CLI" ]] || SSH_PORT="$SSH_PORT_CLI"

    # CLI-перекриття мають пріоритет над значеннями конфігу.
    ADMIN_USER="${ADMIN_USER_OVERRIDE:-${ADMIN_USER:-admin}}"
    ADMIN_EMAIL="${ADMIN_EMAIL_OVERRIDE:-${ADMIN_EMAIL:-}}"
    PROJECT_NAME="${PROJECT_NAME_OVERRIDE:-${PROJECT_NAME:-}}"
    [[ -n "$PROJECT_NAME" ]] || PROJECT_NAME="${PROJECT_PREFIX}-${SITE}"
    SITE_TITLE="${TITLE_OVERRIDE:-${SITE_TITLE:-$SITE}}"
    NGINX_HOST_PORT="${NGINX_HOST_PORT_OVERRIDE:-$NGINX_HOST_PORT}"
    FRONTEND_SUBNET="${FRONTEND_SUBNET_OVERRIDE:-$FRONTEND_SUBNET}"

    MANAGE_FIREWALL="${MANAGE_FIREWALL:-false}"
    ACME_STAGING=false

    # Режим визначає лише публікацію; варіант — спосіб доставки TLS.
    # LAN: прямий порт Nginx, без HTTPS. Internet: власний або центральний Traefik.
    case "$MODE" in
        lan)
            [[ "$CENTRAL_PROXY_CLI" != true ]] || die "--central-proxy доступний лише для --mode internet"
            DEPLOY_VARIANT="lan"
            DOMAIN="${DOMAIN_CLI:-$LAN_DOMAIN}"
            EMAIL=""
            PUBLIC_SCHEME=http
            SECURE_COOKIE=0
            ;;
        internet)
            if [[ "$CENTRAL_PROXY_CLI" == true ]]; then
                DEPLOY_VARIANT="internet-central-proxy"
            else
                DEPLOY_VARIANT="internet-own-traefik"
            fi
            DOMAIN="${DOMAIN_CLI:-$PUBLIC_DOMAIN}"
            EMAIL="${EMAIL:-$ACME_EMAIL}"
            PUBLIC_SCHEME=https
            SECURE_COOKIE=1
            [[ "$STAGING_CLI" != true ]] || ACME_STAGING=true
            ;;
    esac
    # SITE_DOMAIN — сумісна назва для compose і скриптів; у конфігу її більше немає.
    SITE_DOMAIN="$DOMAIN"
}

# Визначаємо унікальну підмережу frontend для нового сайта.
# Явно задана підмережа (у конфігу або старому .env) не змінюється.
resolve_frontend_subnet() {
    [[ "$FRONTEND_SUBNET" == auto ]] || return 0
    local checksum third
    checksum="$(printf '%s' "$PROJECT_NAME" | cksum)"
    checksum="${checksum%% *}"
    third=$((checksum % 200 + 20))
    FRONTEND_SUBNET="172.29.${third}.0/24"
}

# Якщо типовий порт 80 уже зайнятий, для нового LAN-сайта обираємо вільний порт.
# Явно заданий або збережений у .env порт ніколи не змінюється.
resolve_nginx_port() {
    [[ "$MODE" == lan ]] || return 0
    [[ -z "$NGINX_HOST_PORT_OVERRIDE" && "${PORT_PRESERVED:-false}" != true ]] || return 0
    [[ "$NGINX_HOST_PORT" == 80 ]] || return 0
    if port_in_use 80; then
        for port in $(seq 8080 8099); do
            if ! port_in_use "$port"; then
                NGINX_HOST_PORT="$port"
                log WARN "Порт 80 вже використовується; для сайту обрано вільний http-порт $port"
                return 0
            fi
        done
        die "Порт 80 використовується, а вільних портів 8080–8099 не знайдено; задайте --nginx-port"
    fi
}

# Перевіряємо параметри створення central proxy до запису файлів.
validate_proxy_configuration() {
    [[ "$MODE" == internet ]] || die "Central proxy створюється лише в режимі --mode internet"
    [[ "$INIT_PROXY" == true ]] || die "Внутрішня помилка: validate_proxy_configuration без --init-proxy"
    [[ "$CENTRAL_PROXY_CLI" != true ]] || die "--init-proxy не сумісний із --central-proxy"
    valid_slug "$PROJECT_NAME" || die "Некоректне ім'я Docker Compose проєкту для central proxy"
    [[ "$PROXY_NETWORK" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,62}$ ]] || die "Некоректна назва PROXY_NETWORK"
    [[ "$PROXY_NETWORK" != *$'\n'* && "$PROXY_NETWORK" != *$'\r'* ]] || die "PROXY_NETWORK не може містити переноси рядків"
    valid_cidr "$PROXY_SUBNET" || die "PROXY_SUBNET має бути коректним IPv4/CIDR"
    [[ -n "$EMAIL" ]] || die "Для central proxy задайте --email"
    valid_email "$EMAIL" || die "Некоректний ACME email"
    [[ "$EMAIL" != *\\* && "$EMAIL" != *\"* && "$EMAIL" != *\`* ]] || die "ACME email не може містити керівні символи"

    if [[ "$NO_START" != true ]] && command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
        if docker network inspect "$PROXY_NETWORK" >/dev/null 2>&1; then
            local actual
            actual="$(docker network inspect -f '{{(index .IPAM.Config 0).Subnet}}' "$PROXY_NETWORK" 2>/dev/null || true)"
            [[ -z "$actual" || "$actual" == "$PROXY_SUBNET" ]] ||
                die "Мережа $PROXY_NETWORK уже має підмережу $actual, а не $PROXY_SUBNET"
        fi
    fi
}

# Перевіряє всі значення, які потраплять у файли, Docker і WordPress.
# Спершу формати, потім сумісність режиму з HSTS і — наприкінці — списки пакетів.
validate_configuration() {
    local key value list_name item
    for key in ENABLE_REDIS ENABLE_CRON ENABLE_FAIL2BAN MANAGE_FIREWALL ENABLE_HSTS BACKUP_INCLUDE_FILES; do
        value="${!key}"
        [[ "$value" == true || "$value" == false ]] || die "$key має бути true або false"
    done
    [[ "$ENABLE_HSTS" != true || "$MODE" == internet ]] || die "ENABLE_HSTS можна вмикати лише в Internet-режимі"

    [[ "$PROJECT_NAME" =~ ^[a-z0-9][a-z0-9_-]{0,62}$ ]] || die "Некоректне ім'я Docker Compose проєкту (максимум 63 символи)"
    [[ "$PROJECT_PREFIX" =~ ^[a-z0-9][a-z0-9_-]{0,40}$ ]] || die "Некоректний PROJECT_PREFIX"
    [[ "$PROXY_NETWORK" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,62}$ ]] || die "Некоректна назва PROXY_NETWORK"
    [[ "$MYSQL_DATABASE" =~ ^[a-zA-Z0-9_]+$ ]] || die "Некоректна назва MYSQL_DATABASE"
    [[ "$MYSQL_USER" =~ ^[a-zA-Z0-9_]+$ ]] || die "Некоректне ім'я MYSQL_USER"
    for key in WORDPRESS_IMAGE WPCLI_IMAGE NGINX_IMAGE MYSQL_IMAGE TRAEFIK_IMAGE REDIS_IMAGE; do
        value="${!key}"
        [[ -n "$value" && "$value" != *[$'\n'$'\r']* ]] || die "$key має бути непорожнім і не містити переноси рядків"
    done
    [[ "$SITE_TITLE" != *$'\n'* && "$SITE_TITLE" != *$'\r'* ]] || die "SITE_TITLE не може містити переноси рядків"
    [[ "$ADMIN_EMAIL" != *$'\n'* && "$ADMIN_EMAIL" != *$'\r'* ]] || die "ADMIN_EMAIL не може містити переноси рядків"
    [[ "$EMAIL" != *$'\n'* && "$EMAIL" != *$'\r'* ]] || die "ACME_EMAIL не може містити переноси рядків"
    [[ "$ADMIN_USER" =~ ^[a-zA-Z0-9_-]+$ ]] || die "ADMIN_USER може містити лише латинські літери, цифри, дефіс і підкреслення"
    [[ "$ADMIN_EMAIL" != *\\* && "$ADMIN_EMAIL" != *\"* && "$ADMIN_EMAIL" != *\`* &&
       "$EMAIL" != *\\* && "$EMAIL" != *\"* && "$EMAIL" != *\`* ]] || die "Email не може містити керівні символи"
    [[ "$WP_PASSWORD_OVERRIDE" != *$'\n'* && "$WP_PASSWORD_OVERRIDE" != *$'\r'* ]] || die "Пароль адміністратора не може містити переноси рядків"
    if [[ -n "$WP_PASSWORD_OVERRIDE" && ${#WP_PASSWORD_OVERRIDE} -lt 16 ]]; then
        die "Явно заданий пароль адміністратора має містити щонайменше 16 символів"
    fi
    valid_email "$ADMIN_EMAIL" || die "Задайте коректний ADMIN_EMAIL у конфігурації або через --admin-email"

    [[ "$FRONTEND_SUBNET" != "$PROXY_SUBNET" ]] || die "FRONTEND_SUBNET має відрізнятися від PROXY_SUBNET"
    validate_networks
    [[ "$FRONTEND_SUBNET" == */* && "$PROXY_SUBNET" == */* ]] || die "Підмережі мають бути задані у форматі IPv4/CIDR"
    [[ "$SITE_DOMAIN" != *$'\n'* && "$SITE_DOMAIN" != *$'\r'* ]] || die "SITE_DOMAIN не може містити переноси рядків"
    [[ "$DOMAIN" != *$'\n'* && "$DOMAIN" != *$'\r'* ]] || die "DOMAIN не може містити переноси рядків"
    [[ "$PROJECT_NAME" != *$'\n'* && "$PROJECT_NAME" != *$'\r'* && "$PROXY_NETWORK" != *$'\n'* && "$PROXY_NETWORK" != *$'\r'* ]] ||
        die "Назви Compose не можуть містити переноси рядків"
    if [[ "$MODE" == lan ]]; then
        if [[ ! "$NGINX_HOST_PORT" =~ ^[0-9]+$ ]] || (( 10#$NGINX_HOST_PORT < 1 || 10#$NGINX_HOST_PORT > 65535 )); then
            die "NGINX_HOST_PORT має бути в діапазоні 1–65535"
        fi
    fi
    if [[ ! "$SSH_PORT" =~ ^[0-9]+$ ]] || (( 10#$SSH_PORT < 1 || 10#$SSH_PORT > 65535 )); then
        die "SSH_PORT має бути в діапазоні 1–65535"
    fi
    if [[ ! "$BACKUP_RETENTION_DAYS" =~ ^[0-9]+$ ]] || (( 10#$BACKUP_RETENTION_DAYS < 1 )); then
        die "BACKUP_RETENTION_DAYS має бути цілим числом понад нуль"
    fi

    # Internet вимагає домен і email для ACME; LAN — ні.
    if [[ "$MODE" == internet ]]; then
        [[ -n "$DOMAIN" ]] || die "Для Internet задайте PUBLIC_DOMAIN у конфігу або --domain"
        [[ "$EMAIL" != *$'\n'* && "$EMAIL" != *$'\r'* ]] || die "ACME_EMAIL не може містити переноси рядків"
        valid_domain "$DOMAIN" || die "Некоректний домен: $DOMAIN"
        [[ -n "$EMAIL" ]] || die "Для Internet задайте ACME_EMAIL у конфігу або --email"
        valid_email "$EMAIL" || die "Некоректна адреса email: $EMAIL"
    else
        [[ -n "$DOMAIN" ]] || die "Для LAN задайте LAN_DOMAIN у конфігу або --domain"
        [[ "$DOMAIN" =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?)*$ ]] ||
            die "Некоректне LAN-ім'я хоста: $DOMAIN"
    fi
    [[ "$INIT_PROXY" != true || "$DEPLOY_VARIANT" == internet-own-traefik ]] ||
        die "--init-proxy потребує Internet-режиму без --central-proxy"

    # Списки тем і плагінів — це slug-и через пробіл; жодних URL чи shell-фрагментів.
    for list_name in WORDPRESS_THEMES_INSTALL WORDPRESS_PLUGINS_INSTALL; do
        read -r -a items <<< "${!list_name}"
        for item in "${items[@]}"; do
            [[ "$item" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "Некоректний slug теми чи плагіна: $item"
        done
    done
    if [[ -n "$WORDPRESS_LANG_INSTALL" && ! "$WORDPRESS_LANG_INSTALL" =~ ^[a-zA-Z]{2,3}(_[A-Z]{2})?$ ]]; then
        die "Некоректний код мови WordPress: $WORDPRESS_LANG_INSTALL"
    fi
    if [[ -n "$WORDPRESS_THEMES_ACTIVATE" && ! "$WORDPRESS_THEMES_ACTIVATE" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
        die "Некоректний slug активної теми: $WORDPRESS_THEMES_ACTIVATE"
    fi
    if [[ -n "$WORDPRESS_THEMES_ACTIVATE" && " $WORDPRESS_THEMES_INSTALL " != *" $WORDPRESS_THEMES_ACTIVATE "* ]]; then
        die "Активна тема має бути присутня у WORDPRESS_THEMES_INSTALL"
    fi

    # Автоматичне редагування firewall поки не реалізоване; краще явна помилка, ніж часткові правила.
    [[ "$MANAGE_FIREWALL" != true ]] || die "--manage-firewall наразі не підтримується; налаштуйте firewall окремо, не змінюючи правила автоматично"
}

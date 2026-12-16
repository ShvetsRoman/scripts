#!/usr/bin/env bash
# Готуємо шлях сайта, зберігаємо секрети та захищаємо дані на диску.
# shellcheck disable=SC2034

# --- Шлях інсталяції ---

# Визначає абсолютний каталог сайту, розкриває ~, $HOME, ${HOME}, ${PROJECT_NAME} або $PROJECT_NAME і забороняє небезпечні системні шляхи.
# Типово сайт створюється в ~/<site>, якщо INSTALL_DIR не задано; --dir має пріоритет над конфігом.
resolve_install_path() {
    local install_dir="${INSTALL_DIR:-$HOME/$SITE}"
    install_dir="${install_dir/#\~/$HOME}"
    install_dir="${install_dir//"\${HOME}"/$HOME}"
    install_dir="${install_dir//"\$HOME"/$HOME}"
    install_dir="${install_dir//"\${PROJECT_NAME}"/$PROJECT_NAME}"
    install_dir="${install_dir//"\$PROJECT_NAME"/$PROJECT_NAME}"
    INSTALL_DIR="$install_dir"
    [[ "$INSTALL_DIR" == /* ]] || die "Шлях INSTALL_DIR (--dir) має бути абсолютним"
    command -v realpath >/dev/null 2>&1 || die "Потрібна команда realpath"
    INSTALL_DIR="$(realpath -m -- "$INSTALL_DIR")"
    case "$INSTALL_DIR" in
        /|/home|/root|/etc|/usr|/var|/tmp)
            die "Небезпечний шлях інсталяції: $INSTALL_DIR"
            ;;
    esac
}

# Єдина точка підготовки: спочатку проксі, потім звичайний сайт.
# Порядок важливий: спочатку перевіряємо наявні дані, потім створюємо каталоги й секрети.
prepare_installation() {
    resolve_install_path
    if [[ "$INIT_PROXY" == true ]]; then
        validate_proxy_configuration
        prepare_proxy_directory
        return
    fi

    [[ ! -f "$INSTALL_DIR/.env.proxy" ]] ||
        die "Каталог належить central proxy; використайте окремий --dir для сайта"
    load_existing_site
    resolve_frontend_subnet
    resolve_nginx_port
    validate_configuration
    validate_docker_preflight
    prepare_site_directories
    create_or_preserve_secrets
}

# Створює каталоги стека та виставляє права:
# дані й бекапи — приватні, скрипти та файли WordPress — доступні контейнерам.
prepare_site_directories() {
    mkdir -p "$INSTALL_DIR" "$INSTALL_DIR/config/nginx" "$INSTALL_DIR/config/php" "$INSTALL_DIR/config/traefik" \
        "$INSTALL_DIR/data/wordpress" "$INSTALL_DIR/data/mysql" "$INSTALL_DIR/backups" "$INSTALL_DIR/letsencrypt" \
        "$INSTALL_DIR/logs/nginx" "$INSTALL_DIR/scripts"
    chmod 0750 "$INSTALL_DIR" "$INSTALL_DIR/data/mysql" "$INSTALL_DIR/backups" "$INSTALL_DIR/logs" "$INSTALL_DIR/logs/nginx"
    chmod 0755 "$INSTALL_DIR/data/wordpress" "$INSTALL_DIR/scripts"
    chmod 0700 "$INSTALL_DIR/letsencrypt"
}

# Читає попередній .env, щоб повторний запуск не змінював паролі, домен і варіант.
# Старий NO_TRAEFIK підтримується лише для міграції: у нових інсталяціях його немає.
load_existing_site() {
    old_mysql_password="" old_mysql_root_password="" old_wp_admin_password="" old_redis_password=""
    [[ -f "$INSTALL_DIR/.env" ]] || return 0

    local old_variant old_mode old_no_traefik old_domain old_project old_port old_frontend preserve_domain=false
    old_variant="$(read_env_value "$INSTALL_DIR/.env" DEPLOY_VARIANT)"
    old_mode="$(read_env_value "$INSTALL_DIR/.env" DEPLOY_MODE)"
    old_no_traefik="$(read_env_value "$INSTALL_DIR/.env" NO_TRAEFIK)"
    old_domain="$(read_env_value "$INSTALL_DIR/.env" SITE_DOMAIN)"
    old_project="$(read_env_value "$INSTALL_DIR/.env" COMPOSE_PROJECT_NAME)"
    old_port="$(read_env_value "$INSTALL_DIR/.env" NGINX_HOST_PORT)"
    old_frontend="$(read_env_value "$INSTALL_DIR/.env" FRONTEND_SUBNET)"
    # У старих .env варіанта не було: відновлюємо його з DEPLOY_MODE і NO_TRAEFIK.
    if [[ -z "$old_variant" ]]; then
        case "$old_mode" in
            lan) old_variant=lan ;;
            internet) if [[ "$old_no_traefik" == true ]]; then old_variant=internet-central-proxy; else old_variant=internet-own-traefik; fi ;;
        esac
    fi
    # Порт і підмережу зберігаємо, якщо користувач не передав нові значення.
    if [[ -n "$old_port" && -z "$NGINX_HOST_PORT_OVERRIDE" ]]; then
        NGINX_HOST_PORT="$old_port"
        PORT_PRESERVED=true
    fi
    if [[ -n "$old_frontend" && -z "$FRONTEND_SUBNET_OVERRIDE" ]]; then
        FRONTEND_SUBNET="$old_frontend"
    fi
    # Домен зберігаємо лише для того самого варіанта; зміна LAN↔Internet потребує --force.
    if [[ -z "$old_variant" || "$old_variant" == "$DEPLOY_VARIANT" ]]; then
        preserve_domain=true
    elif [[ "$FORCE" != true ]]; then
        die "У наявній інсталяції інший варіант розгортання ($old_variant); для зміни використайте --force"
    fi
    if [[ "$preserve_domain" == true && -n "$old_domain" && -z "$DOMAIN_CLI" ]]; then
        DOMAIN="$old_domain"
    elif [[ "$FORCE" != true && -n "$old_domain" && "$old_domain" != "$DOMAIN" ]]; then
        die "У наявній інсталяції інший домен; для зміни використайте --force"
    fi
    if [[ -n "$old_project" && -z "$PROJECT_NAME_OVERRIDE" ]]; then PROJECT_NAME="$old_project"; fi

    old_mysql_password="$(read_env_value "$INSTALL_DIR/.env" MYSQL_PASSWORD)"
    old_mysql_root_password="$(read_env_value "$INSTALL_DIR/.env" MYSQL_ROOT_PASSWORD)"
    old_wp_admin_password="$(read_env_value "$INSTALL_DIR/.env" WP_ADMIN_PASSWORD)"
    old_redis_password="$(read_env_value "$INSTALL_DIR/.env" REDIS_PASSWORD)"
    if [[ -n "$WP_PASSWORD_OVERRIDE" ]]; then
        [[ "$FORCE" == true ]] || die "Для зміни пароля наявного сайта потрібен --force"
        old_wp_admin_password=""
    fi
}

# Генерує нові секрети лише для нових значень; наявні паролі зберігає.
# WP_PASSWORD_OVERRIDE діє тільки з --force, щоб випадково не змінити пароль адміністратора.
create_or_preserve_secrets() {
    command -v openssl >/dev/null 2>&1 || die "Потрібна команда openssl для створення паролів"
    MYSQL_PASSWORD="${old_mysql_password:-$(openssl rand -hex 24)}"
    MYSQL_ROOT_PASSWORD="${old_mysql_root_password:-$(openssl rand -hex 24)}"
    if [[ -n "$WP_PASSWORD_OVERRIDE" ]]; then
        WP_ADMIN_PASSWORD="$WP_PASSWORD_OVERRIDE"
    else
        WP_ADMIN_PASSWORD="${old_wp_admin_password:-$(openssl rand -hex 24)}"
    fi
    REDIS_PASSWORD=""
    if [[ "$ENABLE_REDIS" == true ]]; then REDIS_PASSWORD="${old_redis_password:-$(openssl rand -hex 24)}"; fi

    # Redis і власний Traefik підключаються як окремі Compose-профілі.
    WORDPRESS_REDIS_HOST=""
    [[ "$ENABLE_REDIS" != true ]] || WORDPRESS_REDIS_HOST=redis
    COMPOSE_PROFILES=""
    if [[ "$DEPLOY_VARIANT" == internet-own-traefik ]]; then COMPOSE_PROFILES=proxy; fi
    if [[ "$ENABLE_REDIS" == true ]]; then COMPOSE_PROFILES="${COMPOSE_PROFILES:+$COMPOSE_PROFILES,}redis"; fi
}

#!/usr/bin/env bash
# Виконуємо початкове встановлення та ідемпотентне налаштування WordPress через WP-CLI.
set -Eeuo pipefail

# WP-CLI використовує спільний каталог із PHP-FPM контейнером.
readonly SITE_ROOT=/var/www/html
readonly WAIT_ATTEMPTS=60
readonly WAIT_SECONDS=2
cd "$SITE_ROOT"

# Перевіряємо доступність MariaDB тим самим PHP-драйвером mysqli, який використовує саме
# WordPress. Консольний клієнт MariaDB в контейнері WP-CLI сумісний із сервером, тому підготовка до бази даних
# у процесі встановлення використовує mysqli.
database_is_ready() {
    # shellcheck disable=SC2016 # PHP-код у php -r не потребує shell-перемінних
    php -r '
        mysqli_report(MYSQLI_REPORT_OFF);
        $host = (string) getenv("WORDPRESS_DB_HOST");
        $port = null;
        if (preg_match("/^(.+):([0-9]+)$/", $host, $matches)) {
            $host = $matches[1];
            $port = (int) $matches[2];
        }
        $link = @mysqli_connect($host, (string) getenv("WORDPRESS_DB_USER"), (string) getenv("WORDPRESS_DB_PASSWORD"), (string) getenv("WORDPRESS_DB_NAME"), $port);
        if ($link === false) {
            exit(1);
        }
        mysqli_close($link);
    ' >/dev/null 2>&1
}

# Даємо MariaDB обмежений час на готовність, щоб помилка була зрозумілою.
wait_for_database() {
    local attempt
    for ((attempt = 1; attempt <= WAIT_ATTEMPTS; attempt++)); do
        if database_is_ready; then return 0; fi
        sleep "$WAIT_SECONDS"
    done
    echo 'База даних не стала доступною за 120 секунд.' >&2
    return 1
}

# Якщо пароль змінили в конфігурації, оновлюємо його для наявного адміністратора.
update_admin_password() {
    [[ "${INSTALL_FORCE:-false}" == true && "${INSTALL_UPDATE_ADMIN_PASSWORD:-false}" == true ]] || return 0
    wp user update "$WORDPRESS_ADMIN_USER" \
        --user_pass="$WORDPRESS_ADMIN_PASSWORD" \
        --path="$SITE_ROOT"
}

# Виконуємо команду WP-CLI без показу пароля в аргументах процесу.
install_core() {
    wp core install \
        --path="$SITE_ROOT" \
        --url="$WORDPRESS_SITE_URL" \
        --title="$WORDPRESS_SITE_TITLE" \
        --admin_user="$WORDPRESS_ADMIN_USER" \
        --admin_password="$WORDPRESS_ADMIN_PASSWORD" \
        --admin_email="$WORDPRESS_ADMIN_EMAIL" \
        --skip-email
}

# Встановлюємо переклад WordPress і мовні пакети компонентів.
install_language() {
    local language="${WORDPRESS_LANG_INSTALL:-}"
    [[ -n "$language" ]] || return 0
    wp language core install "$language" --activate --path="$SITE_ROOT"
    wp language plugin update --all --path="$SITE_ROOT"
    wp language theme update --all --path="$SITE_ROOT"
}

# Ідемпотентно встановлюємо теми та за потреби активуємо вибрану.
install_themes() {
    local theme
    local -a themes=()
    read -r -a themes <<< "${WORDPRESS_THEMES_INSTALL:-}"
    for theme in "${themes[@]}"; do
        if ! wp theme is-installed "$theme" --path="$SITE_ROOT"; then
            wp theme install "$theme" --path="$SITE_ROOT"
        fi
    done
    if [[ -n "${WORDPRESS_THEMES_ACTIVATE:-}" ]]; then
        wp theme activate "$WORDPRESS_THEMES_ACTIVATE" --path="$SITE_ROOT"
    fi
}

# Ідемпотентно встановлюємо та активуємо перелік плагінів.
install_plugins() {
    local plugin
    local -a plugins=()
    read -r -a plugins <<< "${WORDPRESS_PLUGINS_INSTALL:-}"
    for plugin in "${plugins[@]}"; do
        if wp plugin is-installed "$plugin" --path="$SITE_ROOT"; then
            wp plugin activate "$plugin" --path="$SITE_ROOT"
        else
            wp plugin install "$plugin" --activate --path="$SITE_ROOT"
        fi
    done
}

# Redis вмикаємо лише для стека, де явно задано його внутрішній hostname.
configure_redis() {
    [[ -n "${WORDPRESS_REDIS_HOST:-}" ]] || return 0
    if ! wp plugin is-installed redis-cache --path="$SITE_ROOT"; then
        wp plugin install redis-cache --activate --path="$SITE_ROOT"
    else
        wp plugin activate redis-cache --path="$SITE_ROOT"
    fi
    if ! wp redis enable --path="$SITE_ROOT"; then
        echo 'Не вдалося увімкнути Redis object cache; перевірте стан redis-cache та доступність сервісу.' >&2
        return 1
    fi
}

# Чекаємо базу перед перевіркою чи створенням інсталяції.
wait_for_database
if wp core is-installed --path="$SITE_ROOT" >/dev/null 2>&1; then
    if [[ "${INSTALL_FORCE:-false}" == true ]]; then
        wp option update home "$WORDPRESS_SITE_URL" --path="$SITE_ROOT"
        wp option update siteurl "$WORDPRESS_SITE_URL" --path="$SITE_ROOT"
        wp option update admin_email "$WORDPRESS_ADMIN_EMAIL" --path="$SITE_ROOT"
        wp option update blogname "$WORDPRESS_SITE_TITLE" --path="$SITE_ROOT"
        update_admin_password
    fi
else
    install_core
    # Задаємо український часовий пояс, формати дати та постійні посилання.
    wp rewrite structure '/%postname%/' --path="$SITE_ROOT"
    wp option update timezone_string Europe/Kyiv --path="$SITE_ROOT"
    wp option update date_format 'd.m.Y' --path="$SITE_ROOT"
    wp option update time_format 'H:i' --path="$SITE_ROOT"
    wp option update uploads_use_yearmonth_folders 0 --path="$SITE_ROOT"
    wp plugin delete hello --path="$SITE_ROOT" >/dev/null 2>&1 || true
fi

# Застосовуємо додаткове початкове налаштування і при повторному запуску.
install_language
install_themes
install_plugins
configure_redis
echo 'WordPress налаштований.'

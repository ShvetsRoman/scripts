#!/usr/bin/env bash
# Перевіряємо синтаксис, самодостатні конфіги та безпечну генерацію без старту контейнерів.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
INSTALLER="$ROOT/wordpress-stack.sh"

# Читає значення .env без лапок і екранування, як це робить інсталятор.
env_value() {
    bash -Eeuo pipefail -c 'source "$1/lib/common.sh"; read_env_value "$2" "$3"' _ "$ROOT" "$1" "$2"
}

TEMP_HOME="$(mktemp -d)"
HSTS_SITE="hsts-test-$$"
HSTS_CONF="$ROOT/configs/sites/${HSTS_SITE}.conf"
cleanup() { rm -rf -- "$TEMP_HOME"; rm -f -- "$HSTS_CONF"; }
trap cleanup EXIT

# Bash має розбирати entrypoint, модулі та runtime-скрипти без синтаксичних помилок.
for script in "$INSTALLER" "$ROOT"/lib/*.sh "$ROOT"/templates/base/scripts/*.sh; do bash -n "$script"; done

# Модулі можна підключити як бібліотеки без створення файлів чи запуску команд.
for module in "$ROOT"/lib/*.sh; do
    bash -Eeuo pipefail -c 'source "$1"' _ "$module"
done

# Кожен конфіг сайту містить повний набір ключів і не покладається на defaults.
bash -Eeuo pipefail -c '
    source "$1/lib/common.sh"
    source "$1/lib/security.sh"
    for config in "$1"/configs/sites/*.conf; do
        for key in "${REQUIRED_CONFIG_KEYS[@]}"; do
            grep -q "^${key}=" "$config" || {
                echo "ПОМИЛКА: $key відсутній у $config" >&2
                exit 1
            }
        done
    done
    [[ ! -e "$1/configs/defaults" ]]
    [[ ! -e "$1/configs/profiles" ]]
' _ "$ROOT"

# Перевіряємо охоплення CIDR-країв, перетини й відхилення некоректних IPv4 адрес.
bash -Eeuo pipefail -c '
    source "$1/lib/common.sh"
    source "$1/lib/docker.sh"
    for prefix in 0 1 8 16 24 32; do valid_cidr "0.0.0.0/$prefix"; done
    read -r first last < <(cidr_bounds 0.0.0.0/0)
    [[ "$first" == 0 && "$last" == 4294967295 ]]
    if valid_cidr 10.0.0.1/33; then exit 1; fi
    if valid_cidr 999.0.0.1/24; then exit 1; fi
    FRONTEND_SUBNET=10.0.0.0/24 PROXY_SUBNET=10.0.1.0/24 validate_networks
    if (FRONTEND_SUBNET=10.0.0.0/23 PROXY_SUBNET=10.0.1.0/24; validate_networks) >/dev/null 2>&1; then exit 1; fi
' _ "$ROOT"

# Перевіряємо help, обов'язковий режим, назву сайта та відмову від небезпечного firewall.
help_output="$(bash "$INSTALLER" --help)"
grep -q -- '--mode lan|internet' <<< "$help_output"
grep -q -- '--site НАЗВА' <<< "$help_output"
grep -q -- '--central-proxy' <<< "$help_output"
if grep -q -- '--no-traefik' <<< "$help_output"; then
    echo "ПОМИЛКА: застарілий --no-traefik залишився в help" >&2; exit 1
fi
if bash "$INSTALLER" --site templates --no-start >/dev/null 2>&1; then
    echo 'ПОМИЛКА: запуск без --mode прийнято' >&2; exit 1
fi
if bash "$INSTALLER" --mode lan --site '../bad' --no-start >/dev/null 2>&1; then
    echo 'ПОМИЛКА: некоректна назва сайта прийнята' >&2; exit 1
fi
if bash "$INSTALLER" --mode internet --site templates --domain invalid --email x@example.com --no-start >/dev/null 2>&1; then
    echo 'ПОМИЛКА: некоректний Internet-домен прийнято' >&2; exit 1
fi
if HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site templates --manage-firewall --no-start >/dev/null 2>&1; then
    echo 'ПОМИЛКА: небезпечне автоматичне керування firewall прийнято' >&2; exit 1
fi
if bash "$INSTALLER" --mode lan --site templates --central-proxy --no-start >/dev/null 2>&1; then
    echo 'ПОМИЛКА: --central-proxy прийнято в LAN-режимі' >&2; exit 1
fi
if bash "$INSTALLER" --mode internet --site templates --no-traefik --no-start >/dev/null 2>&1; then
    echo 'ПОМИЛКА: видалений --no-traefik усе ще приймається' >&2; exit 1
fi

# Основний LAN-сценарій використовує configs/sites/templates.conf.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site templates --no-start >/dev/null
SITE_DIR="$TEMP_HOME/templates"
[[ -f "$SITE_DIR/.env" && "$(stat -c '%a' "$SITE_DIR/.env")" == 600 ]]
[[ -f "$SITE_DIR/compose.yml" && -f "$SITE_DIR/config/nginx/security-headers.conf" ]]
[[ -f "$SITE_DIR/scripts/restore.sh" && -f "$SITE_DIR/scripts/healthcheck.sh" ]]
[[ -f "$SITE_DIR/scripts/wp-install.sh" ]]
grep -q '^MYSQL_IMAGE=mariadb:11.4$' "$SITE_DIR/.env"
grep -q '^DEPLOY_MODE=lan$' "$SITE_DIR/.env"
grep -q '^DEPLOY_VARIANT=lan$' "$SITE_DIR/.env"
grep -q '^SITE_DOMAIN=wp.home.arpa$' "$SITE_DIR/.env"
grep -q '^SITE_URL=http://wp.home.arpa$' "$SITE_DIR/.env"
grep -q '^SECURE_COOKIE=0$' "$SITE_DIR/.env"
grep -q '^ACME_EMAIL=""$' "$SITE_DIR/.env"
grep -q '^NGINX_HOST_PORT=80$' "$SITE_DIR/.env"
grep -q '^WORDPRESS_DB_HOST=db$' "$SITE_DIR/.env"
grep -q 'limit_req_zone' "$SITE_DIR/config/nginx/default.conf"
if grep -q '^real_ip_header ' "$SITE_DIR/config/nginx/real-ip.conf"; then
    echo 'ПОМИЛКА: LAN конфіг довіряє forwarded-заголовкам без проксі' >&2; exit 1
fi
if grep -q 'Strict-Transport-Security' "$SITE_DIR/config/nginx/security-headers.conf"; then
    echo 'ПОМИЛКА: LAN конфіг містить HSTS' >&2; exit 1
fi
grep -q '^COMPOSE_PROFILES=$' "$SITE_DIR/.env"
# Підготовка до БД має використовувати PHP-драйвер mysqli, а не консольний клієнт WP-CLI.
grep -q 'mysqli_connect' "$SITE_DIR/scripts/wp-install.sh"
if grep -q 'wp db check' "$SITE_DIR/scripts/wp-install.sh"; then
    echo 'ПОМИЛКА: підготовка БД має використовувати mysqli, а не консольний клієнт WP-CLI' >&2
    exit 1
fi

# Каталог встановлення задається у *.conf; --dir має пріоритет над INSTALL_DIR.
cp "$ROOT/configs/sites/templates.conf" "$HSTS_CONF"
sed -i "s|^INSTALL_DIR=.*|INSTALL_DIR=$TEMP_HOME/from-conf|" "$HSTS_CONF"
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site "$HSTS_SITE" --no-start >/dev/null
INSTALL_FROM_CONF="$TEMP_HOME/from-conf"
[[ -f "$INSTALL_FROM_CONF/.env" ]]
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site "$HSTS_SITE" --no-start --dir "$TEMP_HOME/from-cli" >/dev/null
INSTALL_FROM_CLI="$TEMP_HOME/from-cli"
[[ -f "$INSTALL_FROM_CLI/.env" ]]
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site "$HSTS_SITE" --no-start --dir "\$HOME/from-var" >/dev/null
[[ -f "$TEMP_HOME/from-var/.env" ]]
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site "$HSTS_SITE" --no-start --dir "\${HOME}/from-brace" >/dev/null
[[ -f "$TEMP_HOME/from-brace/.env" ]]
sed -i "s|^INSTALL_DIR=.*|INSTALL_DIR=~/from-tilde|" "$HSTS_CONF"
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site "$HSTS_SITE" --no-start >/dev/null
[[ -f "$TEMP_HOME/from-tilde/.env" ]]

# Підстановка ${PROJECT_NAME} та $PROJECT_NAME має підставлятися значенням PROJECT_NAME.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site "$HSTS_SITE" --no-start --dir "\$HOME/01_project/docker/\$PROJECT_NAME" --project-name test-proj >/dev/null
[[ -f "$TEMP_HOME/01_project/docker/test-proj/.env" ]]
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site "$HSTS_SITE" --no-start --dir "\$HOME/01_project/docker/\${PROJECT_NAME}" --project-name test-proj >/dev/null
[[ -f "$TEMP_HOME/01_project/docker/test-proj/.env" ]]
rm -f "$HSTS_CONF"

# Назва WordPress з пробілами/спецсимволами має лишатися одним env-значенням.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site templates --title 'Домашній сайт: тест $1 "реліз"' \
    --no-start --dir "$TEMP_HOME/title-test" >/dev/null
TITLE_DIR="$TEMP_HOME/title-test"
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    (cd "$TITLE_DIR" && docker compose --profile tools config --format json | grep -q 'Домашній сайт: тест')
fi
title_env_line="$(sed -n 's/^SITE_TITLE=//p' "$TITLE_DIR/.env")"
[[ "$title_env_line" == *'Домашній сайт: тест'* && "$title_env_line" == *'реліз'* && "$title_env_line" == *'"' ]]

# Пароль адміністратора з доларом зберігається та читається без втрати символів.
printf '%s\n' "Pass-Word_2026!with\$special" | HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site templates \
    --wp-password-stdin --no-start --dir "$TEMP_HOME/password-test" >/dev/null
PASSWORD_DIR="$TEMP_HOME/password-test"
grep -q '^INSTALL_UPDATE_ADMIN_PASSWORD=true$' "$PASSWORD_DIR/.env"
password_line="$(sed -n 's/^WP_ADMIN_PASSWORD=//p' "$PASSWORD_DIR/.env")"
# shellcheck disable=SC2016 # перевіряємо саме збережений escape-рядок, а не значення змінної
[[ "$password_line" == *'with\$special'* ]]

# Спецсимволи у назві сайта коректно читаються при повторному запуску.
TITLE_PASSWORD="$(sed -n 's/^WP_ADMIN_PASSWORD=//p' "$TITLE_DIR/.env")"
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site templates --no-start --dir "$TITLE_DIR" >/dev/null
grep -Fq "WP_ADMIN_PASSWORD=$TITLE_PASSWORD" "$TITLE_DIR/.env"
PASSWORD_FROM_ENV="$(bash -Eeuo pipefail -c 'source "$1/lib/common.sh"; read_env_value "$2" WP_ADMIN_PASSWORD' _ "$ROOT" "$PASSWORD_DIR/.env")"
[[ "$PASSWORD_FROM_ENV" == "Pass-Word_2026!with\$special" ]]

# Небезпечний шлях або конфігурація не повинні створювати каталог призначення.
if HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site templates --no-start --dir / >/dev/null 2>&1; then
    echo 'ПОМИЛКА: кореневий каталог прийнято як каталог інсталяції' >&2; exit 1
fi
[[ ! -f /compose.yml ]]
if printf 'short\n' | HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site templates \
    --wp-password-stdin --no-start --dir "$TEMP_HOME/password-short" >/dev/null 2>&1; then
    echo 'ПОМИЛКА: слабкий заданий пароль прийнято' >&2; exit 1
fi

# Повторний запуск зберігає ідентифікатор проєкту, секрети та значення назви.
old_project="$(sed -n 's/^COMPOSE_PROJECT_NAME=//p' "$SITE_DIR/.env")"
old_password="$(sed -n 's/^MYSQL_PASSWORD=//p' "$SITE_DIR/.env")"
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site templates --no-start >/dev/null
[[ "$old_password" == "$(sed -n 's/^MYSQL_PASSWORD=//p' "$SITE_DIR/.env")" ]]
[[ "$old_project" == "$(sed -n 's/^COMPOSE_PROJECT_NAME=//p' "$SITE_DIR/.env")" ]]

# Перемикання LAN/Internet не допускається без --force.
if HOME="$TEMP_HOME" bash "$INSTALLER" --mode internet --site templates --domain site.example.com \
    --email admin@example.com --no-start --dir "$SITE_DIR" >/dev/null 2>&1; then
    echo 'ПОМИЛКА: зміну варіанта без --force прийнято' >&2; exit 1
fi

# Redis додається лише за явним прапорцем і зберігає пароль після повторного запуску.
REDIS_DIR="$TEMP_HOME/redis-site"
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site templates --enable-redis --no-start --dir "$REDIS_DIR" >/dev/null
grep -q '^COMPOSE_PROFILES=redis$' "$REDIS_DIR/.env"
grep -q '^WORDPRESS_REDIS_HOST=redis$' "$REDIS_DIR/.env"
redis_env_password="$(sed -n 's/^REDIS_PASSWORD=//p' "$REDIS_DIR/.env")"
redis_wp_password="$(sed -n 's/^WORDPRESS_REDIS_PASSWORD=//p' "$REDIS_DIR/.env")"
[[ "$redis_env_password" == "$redis_wp_password" ]]
redis_password="$(sed -n 's/^REDIS_PASSWORD=//p' "$REDIS_DIR/.env")"
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site templates --enable-redis --no-start --dir "$REDIS_DIR" >/dev/null
[[ "$redis_password" == "$(sed -n 's/^REDIS_PASSWORD=//p' "$REDIS_DIR/.env")" ]]
# Порт LAN можна змінити без редагування шаблонів і зберігається при повторі.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site templates --enable-redis --nginx-port 8088 --no-start --dir "$REDIS_DIR" >/dev/null
grep -q '^NGINX_HOST_PORT=8088$' "$REDIS_DIR/.env"
grep -q '8088:80' "$REDIS_DIR/compose.override.yml"
if HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site templates --nginx-port 70000 --no-start --dir "$REDIS_DIR" >/dev/null 2>&1; then
    echo 'ПОМИЛКА: некоректний NGINX_HOST_PORT прийнято' >&2; exit 1
fi

# HSTS дозволений лише в Internet-режимі. Перевіряємо і відмову для LAN, і генерацію.
cp "$ROOT/configs/sites/templates.conf" "$HSTS_CONF"
sed -i 's/^ENABLE_HSTS=.*/ENABLE_HSTS=true/' "$HSTS_CONF"
if HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site "$HSTS_SITE" --no-start --dir "$TEMP_HOME/hsts-lan" >/dev/null 2>&1; then
    echo 'ПОМИЛКА: HSTS прийнято в LAN-режимі' >&2; exit 1
fi

# Перевіряємо Internet, ACME staging, HSTS та власні Traefik labels.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode internet --site templates \
    --domain example.com --email admin@example.com --staging --no-start --dir "$TEMP_HOME/internet-site" >/dev/null
INTERNET_DIR="$TEMP_HOME/internet-site"
grep -q '^DEPLOY_VARIANT=internet-own-traefik$' "$INTERNET_DIR/.env"
grep -q '^ACME_STAGING=true$' "$INTERNET_DIR/.env"
grep -q '^SECURE_COOKIE=1$' "$INTERNET_DIR/.env"
grep -q 'acme-staging-v02.api.letsencrypt.org' "$INTERNET_DIR/compose.override.yml"
grep -q 'providers.docker.network=.*_frontend' "$INTERNET_DIR/compose.override.yml"
[[ -f "$INTERNET_DIR/config/traefik/traefik.yml" ]]
if grep -q 'Strict-Transport-Security' "$INTERNET_DIR/config/nginx/security-headers.conf"; then
    echo 'ПОМИЛКА: HSTS увімкнено без ENABLE_HSTS=true' >&2; exit 1
fi
HOME="$TEMP_HOME" bash "$INSTALLER" --mode internet --site "$HSTS_SITE" \
    --domain hsts.example.com --email admin@example.com --no-start --dir "$TEMP_HOME/hsts-internet" >/dev/null
grep -q 'Strict-Transport-Security' "$TEMP_HOME/hsts-internet/config/nginx/security-headers.conf"
grep -q '^ENABLE_HSTS=true$' "$TEMP_HOME/hsts-internet/.env"

# Створення central proxy формує лише proxy-файли та залишає ACME storage доступним.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode internet --site templates \
    --email admin@example.com --init-proxy --no-start --dir "$TEMP_HOME/wp-proxy" >/dev/null
PROXY_DIR="$TEMP_HOME/wp-proxy"
[[ -f "$PROXY_DIR/compose.proxy.yml" && -f "$PROXY_DIR/config/traefik/traefik.yml" ]]
[[ -f "$PROXY_DIR/Makefile" && -f "$PROXY_DIR/README.md" ]]
grep -q 'compose.proxy.yml' "$PROXY_DIR/Makefile"
grep -q '^up:' "$PROXY_DIR/Makefile"
[[ ! -f "$PROXY_DIR/.env" && ! -f "$PROXY_DIR/compose.yml" ]]
[[ -f "$PROXY_DIR/letsencrypt/acme.json" && "$(stat -c '%a' "$PROXY_DIR/letsencrypt/acme.json")" == 600 ]]

# Перевіряємо staging-конфіг центрального proxy та не перезапускаємо його в --no-start.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode internet --site templates \
    --email admin@example.com --init-proxy --staging --force --no-start --dir "$TEMP_HOME/wp-proxy-staging" >/dev/null
PROXY_STAGING_DIR="$TEMP_HOME/wp-proxy-staging"
grep -q 'acme-staging-v02.api.letsencrypt.org' "$PROXY_STAGING_DIR/config/traefik/traefik.yml"
if grep -q 'acme-staging-v02.api.letsencrypt.org' "$PROXY_DIR/config/traefik/traefik.yml"; then
    echo 'ПОМИЛКА: staging помилково застосовано до production proxy' >&2; exit 1
fi

# Перевіряємо, що central proxy можна оновити без видалення чинних ACME-даних.
printf 'acme-test-data\n' > "$PROXY_DIR/letsencrypt/acme.json"
HOME="$TEMP_HOME" bash "$INSTALLER" --mode internet --site templates \
    --email admin@example.com --init-proxy --force --no-start --dir "$TEMP_HOME/wp-proxy" >/dev/null
grep -q 'acme-test-data' "$PROXY_DIR/letsencrypt/acme.json"

# Перевіряємо підключення сайта до central proxy без власних опублікованих портів.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode internet --site templates \
    --domain app.example.com --email admin@example.com --central-proxy --no-start --dir "$TEMP_HOME/attached-site" >/dev/null
ATTACHED_DIR="$TEMP_HOME/attached-site"
grep -q '^DEPLOY_VARIANT=internet-central-proxy$' "$ATTACHED_DIR/.env"
grep -q 'external: true' "$ATTACHED_DIR/compose.override.yml"
grep -q 'ports: \[\]' "$ATTACHED_DIR/compose.override.yml"
attached_project="$(env_value "$ATTACHED_DIR/.env" COMPOSE_PROJECT_NAME)"
grep -q "traefik.http.routers.${attached_project}.rule" "$ATTACHED_DIR/compose.override.yml"
attached_frontend_subnet="$(env_value "$ATTACHED_DIR/.env" FRONTEND_SUBNET)"
attached_proxy_subnet="$(env_value "$ATTACHED_DIR/.env" PROXY_SUBNET)"
grep -q "set_real_ip_from ${attached_frontend_subnet};" "$ATTACHED_DIR/config/nginx/real-ip.conf"
grep -q "set_real_ip_from ${attached_proxy_subnet};" "$ATTACHED_DIR/config/nginx/real-ip.conf"
grep -q 'log_format wordpress' "$ATTACHED_DIR/config/nginx/default.conf"
[[ ! -f "$ATTACHED_DIR/config/traefik/traefik.yml" ]]

# Фільтр Fail2ban має шукати саме 429 від rate-limit у форматі журналу Nginx.
FAIL2BAN_FILTER="$ROOT/templates/base/fail2ban/filter.conf"
[[ -f "$FAIL2BAN_FILTER" ]]
grep -q '^failregex = .*"POST /wp-login' "$FAIL2BAN_FILTER"
grep -q ' 429 ' "$FAIL2BAN_FILTER"
if command -v fail2ban-regex >/dev/null 2>&1; then
    FAIL2BAN_LOG="$TEMP_HOME/fail2ban-access.log"
    printf '%s\n' \
        '203.0.113.10 - - [30/Nov/2026:14:00:00 +0200] "POST /wp-login.php HTTP/1.1" 429 123 "-" "curl"' \
        '203.0.113.11 - - [30/Nov/2026:14:00:01 +0200] "GET / HTTP/1.1" 200 1234 "-" "curl"' \
        > "$FAIL2BAN_LOG"
    matched_ips="$(fail2ban-regex "$FAIL2BAN_LOG" "$FAIL2BAN_FILTER" -o ip --print-no-missed)"
    [[ "$matched_ips" == '203.0.113.10' ]] || {
        printf 'ПОМИЛКА: фільтр Fail2ban має банити лише 429 POST login, отримано: %s\n' "$matched_ips" >&2
        exit 1
    }
fi

# У разі наявності Docker перевіряємо злиття всіх Compose-варіантів без запуску.
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    (cd "$SITE_DIR" && docker compose config --quiet)
    (cd "$REDIS_DIR" && docker compose config --quiet)
    (cd "$INTERNET_DIR" && docker compose config --quiet)
    (cd "$PROXY_DIR" && docker compose --env-file .env.proxy -f compose.proxy.yml config --quiet)
    (cd "$PROXY_STAGING_DIR" && docker compose --env-file .env.proxy -f compose.proxy.yml config --quiet)
    (cd "$ATTACHED_DIR" && docker compose config --quiet)
fi

printf 'УСПІХ: shell, самодостатні конфіги, LAN/Internet, central proxy та Compose validation\n'

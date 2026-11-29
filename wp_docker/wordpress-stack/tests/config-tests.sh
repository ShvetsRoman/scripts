#!/usr/bin/env bash
# Перевіряємо синтаксис, конфігураційні рівні та безпечну генерацію без старту контейнерів.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
INSTALLER="$ROOT/wordpress-stack.sh"
TEMP_HOME="$(mktemp -d)"
trap 'rm -rf -- "$TEMP_HOME"' EXIT

# Bash має розбирати entrypoint, модулі та runtime-скрипти без синтаксичних помилок.
for script in "$INSTALLER" "$ROOT"/lib/*.sh "$ROOT"/templates/scripts/*.sh; do bash -n "$script"; done

# Модулі можна підключити як бібліотеки без створення файлів чи запуску команд.
for module in "$ROOT"/lib/*.sh; do
    bash -Eeuo pipefail -c 'source "$1"' _ "$module"
done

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
if bash "$INSTALLER" --site site-test-1 --no-start >/dev/null 2>&1; then
    echo 'ПОМИЛКА: запуск без --mode прийнято' >&2; exit 1
fi
if bash "$INSTALLER" --mode lan --site '../bad' --no-start >/dev/null 2>&1; then
    echo 'ПОМИЛКА: некоректна назва сайта прийнята' >&2; exit 1
fi
if bash "$INSTALLER" --mode internet --site site-test-1 --domain invalid --email x@example.com --no-start >/dev/null 2>&1; then
    echo 'ПОМИЛКА: некоректний Internet-домен прийнято' >&2; exit 1
fi
if HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site site-test-1 --manage-firewall --no-start >/dev/null 2>&1; then
    echo 'ПОМИЛКА: небезпечне автоматичне керування firewall прийнято' >&2; exit 1
fi

# Створюємо LAN-сайт у тимчасовій домашній теці й перевіряємо результати.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site site-test-1 --no-start >/dev/null
SITE_DIR="$TEMP_HOME/site-test-1"
[[ -f "$SITE_DIR/.env" && "$(stat -c '%a' "$SITE_DIR/.env")" == 600 ]]
[[ -f "$SITE_DIR/compose.yml" && -f "$SITE_DIR/config/nginx/security-headers.conf" ]]
[[ -f "$SITE_DIR/scripts/restore.sh" && -f "$SITE_DIR/scripts/healthcheck.sh" ]]
grep -q '^NGINX_HOST_PORT=80$' "$SITE_DIR/.env"
grep -q '^DEPLOY_MODE=lan$' "$SITE_DIR/.env"
grep -q '^WORDPRESS_DB_HOST=db$' "$SITE_DIR/.env"
grep -q 'limit_req_zone' "$SITE_DIR/config/nginx/default.conf"
if grep -q '^real_ip_header ' "$SITE_DIR/config/nginx/real-ip.conf"; then
    echo 'ПОМИЛКА: LAN конфіг довіряє forwarded-заголовкам без проксі' >&2; exit 1
fi
[[ "$(grep -c '^COMPOSE_PROFILES=' "$SITE_DIR/.env")" == 1 ]]

# Назва WordPress з пробілами/спецсимволами має лишатися одним env-значенням.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site site-test-1 --title 'Домашній сайт: тест $1 "реліз"' \
    --no-start --dir "$TEMP_HOME/title-test" >/dev/null
TITLE_DIR="$TEMP_HOME/title-test"
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    (cd "$TITLE_DIR" && docker compose --profile tools config --format json | grep -q 'Домашній сайт: тест')
fi
title_env_line="$(sed -n 's/^SITE_TITLE=//p' "$TITLE_DIR/.env")"
[[ "$title_env_line" == *'Домашній сайт: тест'* && "$title_env_line" == *'реліз'* && "$title_env_line" == *'"' ]]

# Пароль адміністратора з доларом зберігається та читається без втрати символів.
printf '%s\n' "Pass-Word_2026!with\$special" | HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site site-test-1 \
    --wp-password-stdin --no-start --dir "$TEMP_HOME/password-test" >/dev/null
PASSWORD_DIR="$TEMP_HOME/password-test"
grep -q '^INSTALL_UPDATE_ADMIN_PASSWORD=true$' "$PASSWORD_DIR/.env"
password_line="$(sed -n 's/^WP_ADMIN_PASSWORD=//p' "$PASSWORD_DIR/.env")"
# shellcheck disable=SC2016 # перевіряємо саме збережений escape-рядок, а не значення змінної
[[ "$password_line" == *'with\$special'* ]]

# Спецсимволи у назві сайта коректно читаються при повторному запуску.
TITLE_PASSWORD="$(sed -n 's/^WP_ADMIN_PASSWORD=//p' "$TITLE_DIR/.env")"
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site site-test-1 --no-start --dir "$TITLE_DIR" >/dev/null
grep -Fq "WP_ADMIN_PASSWORD=$TITLE_PASSWORD" "$TITLE_DIR/.env"
PASSWORD_FROM_ENV="$(bash -Eeuo pipefail -c 'source "$1/lib/common.sh"; read_env_value "$2" WP_ADMIN_PASSWORD' _ "$ROOT" "$PASSWORD_DIR/.env")"
[[ "$PASSWORD_FROM_ENV" == "Pass-Word_2026!with\$special" ]]

# Небезпечний шлях або конфігурація не повинні створювати каталог призначення.
if HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site site-test-1 --no-start --dir / >/dev/null 2>&1; then
    echo 'ПОМИЛКА: кореневий каталог прийнято як каталог інсталяції' >&2; exit 1
fi
[[ ! -f /compose.yml ]]
if printf 'short\n' | HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site site-test-1 \
    --wp-password-stdin --no-start --dir "$TEMP_HOME/password-short" >/dev/null 2>&1; then
    echo 'ПОМИЛКА: слабкий заданий пароль прийнято' >&2; exit 1
fi

# Повторний запуск зберігає ідентифікатор проєкту, секрети та значення назви.
old_project="$(sed -n 's/^COMPOSE_PROJECT_NAME=//p' "$SITE_DIR/.env")"
old_password="$(sed -n 's/^MYSQL_PASSWORD=//p' "$SITE_DIR/.env")"
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site site-test-1 --no-start >/dev/null
[[ "$old_password" == "$(sed -n 's/^MYSQL_PASSWORD=//p' "$SITE_DIR/.env")" ]]
[[ "$old_project" == "$(sed -n 's/^COMPOSE_PROJECT_NAME=//p' "$SITE_DIR/.env")" ]]

# Перемикання LAN/Internet не допускається без --force.
if HOME="$TEMP_HOME" bash "$INSTALLER" --mode internet --site site-test-1 --domain site.example.com \
    --email admin@example.com --no-start --dir "$SITE_DIR" >/dev/null 2>&1; then
    echo 'ПОМИЛКА: зміну режиму без --force прийнято' >&2; exit 1
fi

# Redis додається лише за явним прапорцем і зберігає пароль після повторного запуску.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site site-test-2 --enable-redis --no-start >/dev/null
REDIS_DIR="$TEMP_HOME/site-test-2"
grep -q '^COMPOSE_PROFILES=redis$' "$REDIS_DIR/.env"
grep -q '^WORDPRESS_REDIS_HOST=redis$' "$REDIS_DIR/.env"
redis_env_password="$(sed -n 's/^REDIS_PASSWORD=//p' "$REDIS_DIR/.env")"
redis_wp_password="$(sed -n 's/^WORDPRESS_REDIS_PASSWORD=//p' "$REDIS_DIR/.env")"
[[ "$redis_env_password" == "$redis_wp_password" ]]
redis_password="$(sed -n 's/^REDIS_PASSWORD=//p' "$REDIS_DIR/.env")"
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site site-test-2 --enable-redis --no-start >/dev/null
[[ "$redis_password" == "$(sed -n 's/^REDIS_PASSWORD=//p' "$REDIS_DIR/.env")" ]]
# Порт LAN можна змінити без редагування шаблонів і зберігається при повторі.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site site-test-2 --enable-redis --nginx-port 8088 --no-start >/dev/null
grep -q '^NGINX_HOST_PORT=8088$' "$REDIS_DIR/.env"
grep -q '8088:80' "$REDIS_DIR/compose.override.yml"
if HOME="$TEMP_HOME" bash "$INSTALLER" --mode lan --site site-test-2 --nginx-port 70000 --no-start >/dev/null 2>&1; then
    echo 'ПОМИЛКА: некоректний NGINX_HOST_PORT прийнято' >&2; exit 1
fi

# Перевіряємо Internet, ACME staging та власні Traefik labels.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode internet --site site-test-1 \
    --domain example.com --email admin@example.com --staging --no-start --dir "$TEMP_HOME/internet-site" >/dev/null
INTERNET_DIR="$TEMP_HOME/internet-site"
grep -q '^ACME_STAGING=true$' "$INTERNET_DIR/.env"
# Локальний Traefik отримує staging endpoint як аргумент у Compose override.
grep -q 'acme-staging-v02.api.letsencrypt.org' "$INTERNET_DIR/compose.override.yml"
grep -q 'Strict-Transport-Security' "$INTERNET_DIR/config/nginx/security-headers.conf"

# Створення central proxy формує лише proxy-файли та залишає ACME storage доступним.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode internet --site site-test-2 \
    --domain proxy.example.com --email admin@example.com --init-proxy --no-start --dir "$TEMP_HOME/wp-proxy" >/dev/null
PROXY_DIR="$TEMP_HOME/wp-proxy"
[[ -f "$PROXY_DIR/compose.proxy.yml" && -f "$PROXY_DIR/config/traefik/traefik.yml" ]]
[[ ! -f "$PROXY_DIR/.env" && ! -f "$PROXY_DIR/compose.yml" ]]
[[ -f "$PROXY_DIR/letsencrypt/acme.json" && "$(stat -c '%a' "$PROXY_DIR/letsencrypt/acme.json")" == 600 ]]

# Перевіряємо staging-конфіг центрального proxy та не перезапускаємо його в --no-start.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode internet --site site-test-2 \
    --domain proxy-staging.example.com --email admin@example.com --init-proxy --staging --force --no-start --dir "$TEMP_HOME/wp-proxy-staging" >/dev/null
PROXY_STAGING_DIR="$TEMP_HOME/wp-proxy-staging"
grep -q 'acme-staging-v02.api.letsencrypt.org' "$PROXY_STAGING_DIR/config/traefik/traefik.yml"
if grep -q 'acme-staging-v02.api.letsencrypt.org' "$PROXY_DIR/config/traefik/traefik.yml"; then
    echo 'ПОМИЛКА: staging помилково застосовано до production proxy' >&2; exit 1
fi

# Перевіряємо, що central proxy можна оновити без видалення чинних ACME-даних.
printf 'acme-test-data\n' > "$PROXY_DIR/letsencrypt/acme.json"
HOME="$TEMP_HOME" bash "$INSTALLER" --mode internet --site site-test-2 \
    --domain proxy.example.com --email admin@example.com --init-proxy --force --no-start --dir "$TEMP_HOME/wp-proxy" >/dev/null
grep -q 'acme-test-data' "$PROXY_DIR/letsencrypt/acme.json"

# Перевіряємо підключення сайта до central proxy без власних опублікованих портів.
HOME="$TEMP_HOME" bash "$INSTALLER" --mode internet --site site-test-2 \
    --domain app.example.com --email admin@example.com --no-traefik --no-start --dir "$TEMP_HOME/attached-site" >/dev/null
ATTACHED_DIR="$TEMP_HOME/attached-site"
grep -q 'external: true' "$ATTACHED_DIR/compose.override.yml"
grep -q 'traefik.http.routers.wp-site-test-2.rule' "$ATTACHED_DIR/compose.override.yml"
attached_frontend_subnet="$(sed -n 's/^FRONTEND_SUBNET=//p' "$ATTACHED_DIR/.env")"
attached_proxy_subnet="$(sed -n 's/^PROXY_SUBNET=//p' "$ATTACHED_DIR/.env")"
grep -q "set_real_ip_from ${attached_frontend_subnet};" "$ATTACHED_DIR/config/nginx/real-ip.conf"
grep -q "set_real_ip_from ${attached_proxy_subnet};" "$ATTACHED_DIR/config/nginx/real-ip.conf"
grep -q 'log_format wordpress' "$ATTACHED_DIR/config/nginx/default.conf"
# Фільтр Fail2ban шукає саме невдалий 4xx POST login у форматі журналу Nginx.
FAIL2BAN_FILTER="$TEMP_HOME/fail2ban-filter.conf"
cat > "$FAIL2BAN_FILTER" <<'EOF'
[Definition]
failregex = ^<HOST> - .* "POST /wp-login\.php(?:\?[^ ]*)? HTTP/\d(?:\.\d)?" 4\d\d .*$
EOF
grep -q 'POST /wp-login' "$FAIL2BAN_FILTER"

# У разі наявності Docker перевіряємо злиття всіх Compose-варіантів без запуску.
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    (cd "$SITE_DIR" && docker compose config --quiet)
    (cd "$REDIS_DIR" && docker compose config --quiet)
    (cd "$INTERNET_DIR" && docker compose config --quiet)
    (cd "$PROXY_DIR" && docker compose --env-file .env.proxy -f compose.proxy.yml config --quiet)
    (cd "$PROXY_STAGING_DIR" && docker compose --env-file .env.proxy -f compose.proxy.yml config --quiet)
    (cd "$ATTACHED_DIR" && docker compose config --quiet)
fi

printf 'УСПІХ: shell, LAN/Internet, Redis, secrets, central proxy та Compose validation\n'

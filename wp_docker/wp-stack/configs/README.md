# Конфігурації WordPress-стека

Формат — прості рядки `KEY=value`. Інсталятор читає значення як дані, не виконує їх як Bash-код і відхиляє невідомі ключі.

## Один повний конфіг на сайт

- `sites/<назва>.conf` — повний самодостатній конфіг конкретного сайта.
- `sites/templates.conf` — еталон із повним переліком налаштувань; скопіюйте його під нову назву.

Окремого `defaults.conf` або профілів режиму немає. Якщо ключа немає у конфігу сайту, інсталятор зупиняється з помилкою, а не підставляє приховане значення. Виняток — `INSTALL_DIR`: порожнє значення або відсутність ключа означають `~/<назва сайту>`; також підтримуються форми `~/...`, `$HOME/...`, `${HOME}/...`, `${PROJECT_NAME}/...` та `$PROJECT_NAME/...`.

Пріоритет: **конфіг сайта → CLI**. Назва сайта не задає режим: один і той самий конфіг можна запустити як `--mode lan`, `--mode internet` або `--mode internet --central-proxy`.

## Домени

- `LAN_DOMAIN` — ім'я хоста для LAN-режиму, наприклад `wp.home.arpa`.
- `PUBLIC_DOMAIN` — публічний домен для Internet-режиму, наприклад `site.example.com`.

`--domain` тимчасово перекриває відповідний домен для вибраного режиму. `SITE_DOMAIN`, `SITE_URL` і `PUBLIC_SCHEME` не задаються у конфігу: інсталятор обчислює їх під час запуску.

## Похідні значення

Ці значення не можна задати у конфігу, бо вони випливають із варіанта розгортання:

- `DEPLOY_VARIANT` — `lan`, `internet-own-traefik` або `internet-central-proxy`;
- чи запускає сайт власний Traefik — визначається варіантом;
- `PUBLIC_SCHEME` — `http` для LAN, `https` для Internet;
- `SECURE_COOKIE` — `0` для LAN, `1` для Internet.

Фактичні значення зберігаються у `.env` інсталяції та показуються в підсумку запуску.

## Приклади запуску

```bash
# LAN
../wordpress-stack.sh --mode lan --site site-test-1

# Internet із власним Traefik
../wordpress-stack.sh --mode internet --site site-test-1 --email you@example.com

# Internet через центральний Traefik
../wordpress-stack.sh --mode internet --site site-test-1 --central-proxy
```

## Повний приклад конфігу

Мінімальний робочий приклад для нового сайта `blog`:

```ini
# configs/sites/blog.conf
# --- Каталог встановлення ---
INSTALL_DIR=

PROJECT_PREFIX=wp
PROJECT_NAME=blog
SITE_TITLE=Мій блог
ADMIN_USER=admin
ADMIN_EMAIL=you@example.com

LAN_DOMAIN=blog.home.arpa
PUBLIC_DOMAIN=blog.example.com
ACME_EMAIL=you@example.com

WORDPRESS_IMAGE=wordpress:php8.3-fpm-alpine
WPCLI_IMAGE=wordpress:cli-php8.3
NGINX_IMAGE=nginx:1.29-alpine
MYSQL_IMAGE=mariadb:11.4
TRAEFIK_IMAGE=traefik:3.7.13
REDIS_IMAGE=redis:7-alpine

MYSQL_DATABASE=wordpress
MYSQL_USER=wordpress

PHP_MEMORY_LIMIT=256M
UPLOAD_LIMIT=64M
POST_MAX_SIZE=64M
MAX_EXECUTION_TIME=300
MAX_INPUT_VARS=3000

DB_MEMORY_LIMIT=768m
WP_MEMORY_LIMIT=512m
WPCLI_MEMORY_LIMIT=256m
NGINX_MEMORY_LIMIT=128m
TRAEFIK_MEMORY_LIMIT=128m
REDIS_MEMORY_LIMIT=128m
REDIS_MAXMEMORY=96mb
PIDS_LIMIT=128
DB_PIDS_LIMIT=300

FRONTEND_SUBNET=auto
PROXY_NETWORK=wp_proxy
PROXY_SUBNET=172.31.250.0/24
NGINX_HOST_PORT=80

BACKUP_RETENTION_DAYS=14
BACKUP_INCLUDE_FILES=true

ENABLE_REDIS=false
ENABLE_CRON=false
ENABLE_FAIL2BAN=false
SSH_PORT=22
ENABLE_HSTS=false

WORDPRESS_LANG_INSTALL=
WORDPRESS_THEMES_INSTALL=
WORDPRESS_THEMES_ACTIVATE=
WORDPRESS_PLUGINS_INSTALL=
```

Пояснення до прикладу:

- `FRONTEND_SUBNET=auto` працює для нового сайта; для наявного можна вказати явний CIDR.
- `NGINX_HOST_PORT` використовується лише в LAN; в Internet порт не публікується.
- `ENABLE_HSTS=true` дозволено лише для Internet.
- `PROXY_NETWORK`/`PROXY_SUBNET` мають збігатися з центральним proxy.
- Секрети (`MYSQL_PASSWORD`, `WP_ADMIN_PASSWORD`, `REDIS_PASSWORD`) у конфігу не задаються: вони генеруються в `.env`.

## Приклади перекриття через CLI

CLI не змінює файл конфігу, а лише поточний запуск:

```bash
# Тимчасово інший домен.
../wordpress-stack.sh --mode internet --site blog --domain test.example.com

# Тимчасово інший LAN-порт.
../wordpress-stack.sh --mode lan --site blog --nginx-port 8088

# Тимчасово інша підмережа.
../wordpress-stack.sh --mode lan --site blog --frontend-subnet 172.29.60.0/24

# Тимчасово інший ACME email.
../wordpress-stack.sh --mode internet --site blog --email other@example.com
```

## Приклад перевірки конфігу

```bash
# 1. Перевірити, що всі ключі на місці.
for key in PROJECT_PREFIX PROJECT_NAME LAN_DOMAIN PUBLIC_DOMAIN ACME_EMAIL; do
  grep -q "^${key}=" configs/sites/blog.conf || echo "немає $key"
done

# 2. Згенерувати файли без запуску.
../wordpress-stack.sh --mode internet --site blog --no-start

# 3. Перевірити злитий Compose.
cd ~/blog && make config

# 4. Перевірити, який варіант збережено.
grep -E 'DEPLOY_MODE|DEPLOY_VARIANT|SITE_DOMAIN' ~/blog/.env
```

## Ключі за призначенням

- Каталог встановлення: `INSTALL_DIR`; за замовчуванням — `~/<назва сайту>`.
- Ідентичність: `PROJECT_PREFIX`, `PROJECT_NAME`, `SITE_TITLE`.
- Домени та ACME: `LAN_DOMAIN`, `PUBLIC_DOMAIN`, `ACME_EMAIL`, `ADMIN_EMAIL`.
- Образи: `WORDPRESS_IMAGE`, `WPCLI_IMAGE`, `NGINX_IMAGE`, `MYSQL_IMAGE` (MariaDB), `TRAEFIK_IMAGE`, `REDIS_IMAGE`.
- Ресурси: `PHP_MEMORY_LIMIT`, `UPLOAD_LIMIT`, `POST_MAX_SIZE`, `MAX_EXECUTION_TIME`, `MAX_INPUT_VARS`, `*_MEMORY_LIMIT`, `PIDS_LIMIT`, `DB_PIDS_LIMIT`.
- Мережі: `FRONTEND_SUBNET` (`auto` для нового сайта або явний IPv4/CIDR), `PROXY_NETWORK`, `PROXY_SUBNET`.
- Публікація LAN: `NGINX_HOST_PORT`.
- Резервні копії: `BACKUP_RETENTION_DAYS`, `BACKUP_INCLUDE_FILES`.
- Безпека: `ENABLE_HSTS`, `ENABLE_FAIL2BAN`, `SSH_PORT`.
- Початкове наповнення: `WORDPRESS_LANG_INSTALL`, `WORDPRESS_THEMES_INSTALL`, `WORDPRESS_THEMES_ACTIVATE`, `WORDPRESS_PLUGINS_INSTALL`.

`ENABLE_HSTS=true` дозволено лише для Internet. У LAN HSTS не має сенсу й відхиляється.

Кожен активний параметр у `.conf` супроводжується коментарем українською мовою. Секрети не зберігайте тут: паролі генеруються у приватному `.env` інсталяції.

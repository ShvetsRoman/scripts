# Конфігурації WordPress-стека

Формат — прості рядки `KEY=value`. Інсталятор читає значення як дані, не виконує їх як Bash-код і відхиляє невідомі ключі.

## Рівні конфігурації

- `defaults/defaults.conf` — спільні значення образів, ресурсів і функцій.
- `profiles/lan.conf` та `profiles/internet.conf` — параметри режиму запуску.
- `sites/<назва>.conf` — параметри конкретного сайта.
- `sites/templates.conf` — шаблон із повним переліком налаштувань сайту; скопіюйте його під нову назву.

Пріоритет: defaults → профіль режиму → сайт → CLI. Назва сайта не задає режим: кожен сайт можна запустити з `--mode lan` або `--mode internet`.

## Приклади запуску

```bash
../wordpress-stack.sh --mode lan --site site-test-1
../wordpress-stack.sh --mode internet --site site-test-1 --domain example.com --email you@example.com
```

## Ключі за призначенням

- Образи: `WORDPRESS_IMAGE`, `WPCLI_IMAGE`, `NGINX_IMAGE`, `MYSQL_IMAGE` (MariaDB), `TRAEFIK_IMAGE`, `REDIS_IMAGE`.
- Ресурси: `PHP_MEMORY_LIMIT`, `UPLOAD_LIMIT`, `POST_MAX_SIZE`, `MAX_EXECUTION_TIME`, `MAX_INPUT_VARS`, `*_MEMORY_LIMIT`, `PIDS_LIMIT`, `DB_PIDS_LIMIT`.
- Мережі: `FRONTEND_SUBNET` (`auto` для нового сайта або явний IPv4/CIDR), `PROXY_NETWORK`, `PROXY_SUBNET`.
- Резервні копії: `BACKUP_RETENTION_DAYS`, `BACKUP_INCLUDE_FILES` (типово `true` — база і файли сайту).
- Режим і ACME: `SITE_DOMAIN`, `PUBLIC_SCHEME`, `ENABLE_TRAEFIK`, `ENABLE_HSTS`, `ACME_EMAIL`, `ACME_STAGING`.
- Початкове наповнення: `WORDPRESS_LANG_INSTALL`, `WORDPRESS_THEMES_INSTALL`, `WORDPRESS_THEMES_ACTIVATE`, `WORDPRESS_PLUGINS_INSTALL`.

Кожен активний параметр у `.conf` супроводжується коментарем українською мовою. Секрети не зберігайте тут: паролі генеруються у приватному `.env` інсталяції.

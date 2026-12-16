#!/usr/bin/env bash
# Перевіряємо стан сервісів та доступність сайту за його публічною адресою.
set -Eeuo pipefail

# Завантажуємо параметри з безпечного інсталяторського .env у каталозі сайта.
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
SITE_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
cd "$SITE_DIR"
[[ -f .env ]] || { echo 'Файл .env не знайдено в каталозі сайта.' >&2; exit 1; }
set -a
# shellcheck disable=SC1091
source .env
set +a

# Переконуємося, що основні сервіси працюють, а не лише створені.
for service in db wordpress nginx; do
    if ! docker compose ps --status running --services | grep -qx "$service"; then
        printf 'Сервіс %s не працює.\n' "$service" >&2
        docker compose ps
        exit 1
    fi
done

# HTTP-код успіху підтверджує, що nginx і WordPress відповідають клієнту.
if ! command -v curl >/dev/null 2>&1; then
    echo 'Для HTTP-перевірки встановіть curl.' >&2
    exit 1
fi
curl --fail --silent --show-error --output /dev/null --max-time 15 "$SITE_URL" || {
    printf 'Сайт не відповідає за адресою %s\n' "$SITE_URL" >&2
    exit 1
}
printf 'Перевірка успішна: %s\n' "$SITE_URL"

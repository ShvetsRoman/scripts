#!/usr/bin/env bash
# Відновлюємо базу даних та (за типом архіву) файли сайту.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
SITE_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
cd "$SITE_DIR"
[[ -f .env ]] || { echo 'Файл .env не знайдено в каталозі сайта.' >&2; exit 1; }

backup_name="${1:-}"
[[ -n "$backup_name" ]] || { echo 'Використання: restore.sh <назва-файлу>' >&2; exit 2; }
backup_file="backups/$backup_name"
[[ -f "$backup_file" ]] || { echo "Резервну копію не знайдено: $backup_file" >&2; exit 1; }

set -a
# shellcheck disable=SC1091
source .env
set +a

# Повний .tar.gz містить .env, database.sql і data/wordpress; .sql.gz — лише базу.
# Перед перезаписом скрипт запитує підтвердження в інтерактивному режимі.
if [[ "$backup_name" == *.tar.gz ]]; then
    [[ "$backup_name" =~ ^[A-Za-z0-9_.-]+-full-[0-9]{8}-[0-9]{6}-[0-9]{9}\.tar\.gz$ ]] ||
        { echo 'Некоректна назва повної резервної копії.' >&2; exit 2; }
    restore_dir="$(mktemp -d "${TMPDIR:-/tmp}/wordpress-restore.XXXXXX")"
    trap 'rm -rf -- "$restore_dir"' EXIT
    tar -C "$restore_dir" -xzf "$backup_file"
    [[ -f "$restore_dir/.env" && -s "$restore_dir/database.sql" && -d "$restore_dir/data/wordpress" ]] ||
        { echo 'Повна резервна копія містить не всі необхідні файли.' >&2; exit 1; }
    read -r -p "Базу ${COMPOSE_PROJECT_NAME} і файли сайту буде перезаписано. Продовжити? [y/N] " confirm
    [[ "$confirm" == y || "$confirm" == Y ]] || { echo 'Відновлення скасовано.'; exit 0; }
    temporary_sql="$restore_dir/database.sql"
    docker compose stop nginx wordpress
    docker compose exec -T db sh -c \
        'MYSQL_PWD="$MYSQL_PASSWORD" mariadb -u"$MYSQL_USER" "$MYSQL_DATABASE"' < "$temporary_sql"
    rm -rf -- "$SITE_DIR/data/wordpress"
    cp -a -- "$restore_dir/data/wordpress" "$SITE_DIR/data/wordpress"
    docker compose up -d --wait
    trap - EXIT; rm -rf -- "$restore_dir"
    printf 'Повну резервну копію відновлено: %s\n' "$backup_file"
else
    [[ "$backup_name" =~ ^[A-Za-z0-9_.-]+\.sql\.gz$ ]] || { echo 'Некоректна назва резервної копії.' >&2; exit 2; }
    read -r -p "Базу ${COMPOSE_PROJECT_NAME} буде перезаписано. Продовжити? [y/N] " confirm
    [[ "$confirm" == y || "$confirm" == Y ]] || { echo 'Відновлення скасовано.'; exit 0; }
    gzip -t -- "$backup_file"
    temporary_sql="$(mktemp "${TMPDIR:-/tmp}/wordpress-restore.XXXXXX.sql")"
    trap 'rm -f -- "$temporary_sql"' EXIT
    gzip -dc -- "$backup_file" > "$temporary_sql"
    chmod 0600 "$temporary_sql"
    docker compose exec -T db sh -c \
        'MYSQL_PWD="$MYSQL_PASSWORD" mariadb -u"$MYSQL_USER" "$MYSQL_DATABASE"' < "$temporary_sql"
    rm -f -- "$temporary_sql"
    trap - EXIT
    printf 'Базу відновлено з %s\n' "$backup_file"
fi

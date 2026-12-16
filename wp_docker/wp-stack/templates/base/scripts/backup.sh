#!/usr/bin/env bash
# Створюємо резервну копію бази даних та (за налаштуванням) файлів сайту.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
SITE_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd -P)"
cd "$SITE_DIR"
[[ -f .env ]] || { echo 'Файл .env не знайдено в каталозі сайта.' >&2; exit 1; }

set -a
# shellcheck disable=SC1091
source .env
set +a

mkdir -p backups
chmod 0700 backups
stamp="$(date '+%Y%m%d-%H%M%S-%N')"
temporary="${SITE_DIR}/backups/${COMPOSE_PROJECT_NAME}-tmp-${stamp}.tar.gz"
work="$(mktemp -d "${TMPDIR:-/tmp}/wordpress-backup.XXXXXX")"
cleanup() { rm -f -- "$temporary"; rm -rf -- "$work"; }
trap cleanup EXIT

# Повний режим: дамп бази + .env + файли WordPress в один архів.
# Архів створюється в тимчасовому каталозі й перейменовується лише після успіху.
if [[ "${BACKUP_INCLUDE_FILES:-false}" == true ]]; then
    install -m 0600 /dev/null "$work/database.sql"
    (
        cd "$SITE_DIR"
        docker compose exec -T db sh -c \
            'MYSQL_PWD="$MYSQL_PASSWORD" mariadb-dump --single-transaction --quick --routines --triggers --no-tablespaces -u"$MYSQL_USER" "$MYSQL_DATABASE"' \
            > "$work/database.sql"
    )
    [[ -s "$work/database.sql" ]] || { echo 'Не вдалося створити дамп бази даних.' >&2; exit 1; }
    tar --warning=no-file-changed -czf "$temporary" -C "$SITE_DIR" .env \
        -C "$work" database.sql -C "$SITE_DIR" data/wordpress
    chmod 0600 "$temporary"
    output="backups/${COMPOSE_PROJECT_NAME}-full-$(date '+%Y%m%d-%H%M%S-%N').tar.gz"
    mv -- "$temporary" "$output"
    rm -rf -- "$work"
    trap - EXIT
    rm -f -- "$temporary"
    find backups -type f -name "${COMPOSE_PROJECT_NAME}-full-*.tar.gz" -mtime "+${BACKUP_RETENTION_DAYS:-14}" -delete
    printf 'Повну резервну копію створено: %s\n' "$output"
else
    # Режим лише бази: швидше й менше, але файли WordPress не відновлюються.
    temporary="${SITE_DIR}/backups/${COMPOSE_PROJECT_NAME}-db-${stamp}.sql.gz.tmp"
    install -m 0600 /dev/null "$temporary"
    (
        cd "$SITE_DIR"
        docker compose exec -T db sh -c \
            'MYSQL_PWD="$MYSQL_PASSWORD" mariadb-dump --single-transaction --quick --no-tablespaces -u"$MYSQL_USER" "$MYSQL_DATABASE"' \
            | gzip -c > "$temporary"
    )
    [[ -s "$temporary" ]] || { echo 'Не вдалося створити дамп бази даних.' >&2; exit 1; }
    chmod 0600 "$temporary"
    output="backups/${COMPOSE_PROJECT_NAME}-db-${stamp}.sql.gz"
    mv -- "$temporary" "$output"
    find backups -type f -name "${COMPOSE_PROJECT_NAME}-db-*.sql.gz" -mtime "+${BACKUP_RETENTION_DAYS:-14}" -delete
    printf 'Резервну копію бази створено: %s\n' "$output"
fi
cleanup
trap - EXIT

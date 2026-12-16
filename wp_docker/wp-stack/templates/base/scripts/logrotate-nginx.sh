#!/usr/bin/env bash
# Безпечно очищаємо та стискаємо журнали Nginx без перезапуску контейнера.
set -Eeuo pipefail

# Журнал доступний у каталозі інсталяції через bind mount.
log_dir="logs/nginx"
[[ -d "$log_dir" ]] || { echo "Каталог журналів не знайдено: $log_dir" >&2; exit 1; }

# Копіюємо журнал у тимчасовий файл, перш ніж обрізати відкритий Nginx файл.
# Точність часу включає наносекунди, щоб два cron-запуски не перезаписали архів.
shopt -s nullglob
for log_file in "$log_dir"/*.log; do
    [[ -f "$log_file" ]] || continue
    stamp="$(date '+%Y%m%d-%H%M%S-%N')"
    rotated="${log_file%.log}-${stamp}.log"
    temporary="${rotated}.tmp"
    cp -- "$log_file" "$temporary"
    chmod 0600 "$temporary"
    : > "$log_file"
    gzip -- "$temporary"
    mv -- "${temporary}.gz" "${rotated}.gz"
done

# Зберігаємо стислі журнали останні 30 днів.
find "$log_dir" -type f -name '*.log.gz' -mtime +30 -delete

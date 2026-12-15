#!/usr/bin/env bash
# ============================================================
# themes_manager — єдина тема для набору консольних додатків
# ============================================================

set -u

TM_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export TM_ROOT

# shellcheck source=lib/common.sh
. "$TM_ROOT/lib/common.sh"
# shellcheck source=lib/palette.sh
. "$TM_ROOT/lib/palette.sh"
# shellcheck source=lib/detect.sh
. "$TM_ROOT/lib/detect.sh"
# shellcheck source=lib/reload.sh
. "$TM_ROOT/lib/reload.sh"

# Адаптери
for _adapter in "$TM_ROOT"/adapters/*.sh; do
    [ -f "$_adapter" ] || continue
    # shellcheck disable=SC1090
    . "$_adapter"
done
unset _adapter

# Глобальні прапорці запуску. Їх змінюють команди apply/restore.
TM_DRY_RUN=0   # 1 — лише показати diff, нічого не записувати
TM_FORCE=0     # 1 — зарезервовано для сумісності, наразі не впливає
TM_RELOAD=1    # 0 — не перезавантажувати додатки після apply
TM_NO_BACKUP=0 # 1 — не створювати бекап під час apply (--no-backup)

# Довідка CLI. Тримайте у синхроні з розбором параметрів у cmd_apply/cmd_restore.
usage() {
    cat <<'EOF'
Використання:
  theme.sh list
  theme.sh current
  theme.sh doctor
  theme.sh apply <тема> [--only a,b] [--dry-run] [--no-reload] [--no-backup] [--force]
  theme.sh restore [--backup <timestamp>] [--dry-run]
  theme.sh new <назва> --from <базова>
  theme.sh help

Команди:
  list      показати доступні палітри
  current   показати активну тему
  doctor    перевірити додатки, конфіги та палітри
  apply     застосувати тему до всіх або вибраних додатків
  restore   відновити файли з бекапу
  new       створити нову палітру на основі наявної

Параметри apply:
  --only a,b     застосувати лише до вказаних додатків
  --dry-run      показати зміни, нічого не записувати
  --no-reload    не перезавантажувати додатки
  --no-backup    не створювати бекап змін
  --force        зарезервовано, наразі не впливає

Параметри restore:
  --backup <час> відновити конкретний бекап (типово — останній)
  --dry-run      показати, що буде відновлено

Коди виходу:
  0 — успіх, 1 — помилка виконання, 2 — помилка аргументів
EOF
}

# Показує всі палітри з palettes/*.conf.
# Активна тема (вміст .current) позначається зірочкою.
cmd_list() {
    local current="" name
    current="$(cat "$TM_CURRENT_FILE" 2>/dev/null || true)"

    tm_info "Доступні палітри:"
    for name in $(tm_palette_list); do
        if [ "$name" = "$current" ]; then
            printf '  * %-20s %s\n' "$name" "$(palette_label "$name")"
        else
            printf '    %-20s %s\n' "$name" "$(palette_label "$name")"
        fi
    done
}

# Читає людську назву теми з поля THEME_LABEL у файлі палітри.
palette_label() {
    local file
    file="$(tm_palette_file "$1")"
    grep -E '^THEME_LABEL=' "$file" 2>/dev/null | head -n 1 | cut -d= -f2- | tr -d '"'
}

# Показує активну тему з .current або попереджає, що вона не встановлена.
cmd_current() {
    if [ -f "$TM_CURRENT_FILE" ]; then
        tm_info "Активна тема: $(cat "$TM_CURRENT_FILE")"
    else
        tm_warn "Активна тема не встановлена"
    fi
}

# Діагностика: де лежать конфіги/дані, які додатки виявлено
# та чи валідні всі палітри.
cmd_doctor() {
    tm_info "Каталог проєкту: $TM_ROOT"
    tm_info "Конфіги: $TM_CONFIG_HOME"
    tm_info "Дані: $TM_DATA_HOME"
    echo
    tm_info "Додатки:"
    tm_detect_all
    echo
    tm_info "Палітри:"
    local name errors=0
    for name in $(tm_palette_list); do
        if tm_palette_validate "$name" >/dev/null 2>&1; then
            printf '  OK   %s\n' "$name"
        else
            printf '  FAIL %s\n' "$name"
            errors=$((errors + 1))
        fi
    done
    echo
    if [ "$errors" -eq 0 ]; then
        tm_ok "Усі палітри валідні"
    else
        tm_err "$errors палітр(и) з помилками"
    fi
}

# Застосовує палітру до додатків.
# Параметри: <тема> [--only a,b] [--dry-run] [--no-reload] [--no-backup] [--force]
# Повертає 0, якщо всі вибрані додатки оброблено без помилок.
cmd_apply() {
    local theme="" only=""
    while [ $# -gt 0 ]; do
        case "$1" in
            --only)
                only="${2:-}"
                shift 2
                ;;
            --dry-run)
                TM_DRY_RUN=1
                shift
                ;;
            --no-reload)
                TM_RELOAD=0
                shift
                ;;
            --no-backup)
                TM_NO_BACKUP=1
                shift
                ;;
            --force)
                TM_FORCE=1
                shift
                ;;
            -*)
                tm_err "Невідомий параметр: $1"
                return 2
                ;;
            *)
                if [ -z "$theme" ]; then theme="$1"; else
                    tm_err "Зайвий аргумент: $1"
                    return 2
                fi
                shift
                ;;
        esac
    done

    [ -n "$theme" ] || {
        tm_err "Не вказано тему"
        usage
        return 2
    }

    # Валідація палітри та завантаження THEME_* у середовище.
    tm_palette_load "$theme" || return 1

    # Бекап створюється лише для реального запису, не для dry-run
    # і не з --no-backup.
    if [ "$TM_DRY_RUN" = 0 ] && [ "$TM_NO_BACKUP" = 0 ]; then
        tm_begin_run "$theme" || return 1
    fi

    local app changed=0 skipped=0 failed=0
    local apps
    apps="$(tm_resolve_apps "$only")"

    # Обробляємо додатки по черзі: невідомий — помилка,
    # відсутній конфіг — SKIP, збій адаптера — FAIL.
    for app in $apps; do
        if ! tm_is_known_app "$app"; then
            tm_err "Невідомий додаток: $app"
            failed=$((failed + 1))
            continue
        fi

        if ! tm_app_detected "$app"; then
            tm_skip "$app (конфіг не знайдено)"
            skipped=$((skipped + 1))
            continue
        fi

        tm_info "$app"
        local before="${#TM_CHANGED_APPS[@]}"
        if "tm_apply_$app"; then
            if [ "${#TM_CHANGED_APPS[@]}" -gt "$before" ]; then
                changed=$((changed + 1))
            else
                tm_log "  ${TM_C_DIM}= без змін${TM_C_RESET}"
            fi
        else
            failed=$((failed + 1))
            tm_err "$app: не вдалося застосувати тему"
        fi
    done

    echo
    if [ "$TM_DRY_RUN" = 1 ]; then
        tm_info "DRY-RUN: змінено: $changed, пропущено: $skipped, помилок: $failed"
        tm_info "Бекапи не створювалися"
    else
        # .current оновлюємо лише після повного успішного apply,
        # щоб --only і часткові збої не змінювали активну тему.
        if [ -z "$only" ] && [ "$failed" -eq 0 ]; then
            printf '%s\n' "$theme" >"$TM_CURRENT_FILE" || {
                tm_err "Не вдалося оновити $TM_CURRENT_FILE"
                return 1
            }
        fi
        tm_ok "Тема «$TM_THEME_LABEL» застосована: $changed, пропущено: $skipped, помилок: $failed"
        if [ "$TM_NO_BACKUP" = 1 ]; then
            tm_info "Бекап не створювався (--no-backup)"
        else
            tm_info "Бекап: $TM_BACKUP_DIR"
        fi

        if [ "$failed" -gt 0 ]; then
            tm_warn "Не всі додатки оновлено"
        fi

        local app_reload
        for app_reload in "${TM_CHANGED_APPS[@]:-}"; do
            [ -n "$app_reload" ] || continue
            tm_reload_app "$app_reload"
        done
    fi

    [ "$failed" -eq 0 ]
}

# Відновлює файли з бекапу.
# Параметри: [--backup <час>] [--dry-run]
# Без --backup береться найновіший бекап із непорожнім manifest.txt.
# Активна тема в .current не змінюється.
cmd_restore() {
    local ts="" dir
    while [ $# -gt 0 ]; do
        case "$1" in
            --backup)
                ts="${2:-}"
                shift 2
                ;;
            --dry-run)
                TM_DRY_RUN=1
                shift
                ;;
            *)
                tm_err "Невідомий параметр: $1"
                return 2
                ;;
        esac
    done

    if [ -n "$ts" ]; then
        case "$ts" in
            [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]_[0-9][0-9]-[0-9][0-9]-[0-9][0-9] | \
            [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]_[0-9][0-9]-[0-9][0-9]-[0-9][0-9]_[0-9]*) ;;
            *)
                tm_err "Некоректний час бекапу: $ts"
                return 2
                ;;
        esac
        dir="$TM_BACKUP_ROOT/$ts"
    else
        # Каталоги бекапів мають імена-таймстемпи, тому sort дає
        # хронологічний порядок, а останній елемент — найновіший.
        local cand
        dir=""
        while IFS= read -r cand; do
            [ -n "$cand" ] || continue
            if [ -s "$cand/manifest.txt" ]; then
                dir="$cand"
            fi
        done < <(find "$TM_BACKUP_ROOT" -name manifest.txt -printf '%h\n' 2>/dev/null | sort)
        if [ -z "$dir" ]; then
            dir="$(find "$TM_BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort | tail -n 1)"
        fi
    fi

    [ -n "$dir" ] && [ -d "$dir" ] || {
        tm_err "Бекап не знайдено"
        return 1
    }
    [ -s "$dir/manifest.txt" ] || {
        tm_err "Бекап порожній (немає змін): $dir"
        return 1
    }

    tm_info "Відновлення з $dir"

    # manifest.txt: M — файл існував і має копію, C — файл було створено.
    local kind app path src rc=0
    while IFS=$'\t' read -r kind app path; do
        [ -n "$kind" ] || continue
        case "$kind" in
            M)
                src="$dir/files/${path#/}"
                if [ ! -f "$src" ]; then
                    tm_warn "Немає копії: $src"
                    rc=1
                    continue
                fi
                if [ "$TM_DRY_RUN" = 1 ]; then
                    tm_info "буде відновлено: $path"
                else
                    if ! mkdir -p "$(dirname "$path")"; then
                        tm_err "Не вдалося створити каталог для $path"
                        rc=1
                        continue
                    fi
                    if cp -a -- "$src" "$path"; then
                        tm_ok "відновлено: $path"
                    else
                        tm_err "Не вдалося відновити: $path"
                        rc=1
                    fi
                fi
                ;;
            C)
                if [ "$TM_DRY_RUN" = 1 ]; then
                    tm_info "буде видалено: $path"
                elif rm -f -- "$path"; then
                    tm_ok "видалено: $path"
                else
                    tm_err "Не вдалося видалити: $path"
                    rc=1
                fi
                ;;
        esac
    done <"$dir/manifest.txt"

    if [ "$TM_DRY_RUN" = 0 ]; then
        tm_info "Активна тема у .current не змінена"
    fi

    return "$rc"
}

# Створює похідну палітру: копіює базову та оновлює THEME_SLUG/THEME_LABEL.
# Параметри: <назва-slug> --from <базова>
cmd_new() {
    local name="" from=""
    while [ $# -gt 0 ]; do
        case "$1" in
            --from)
                from="${2:-}"
                shift 2
                ;;
            -*)
                tm_err "Невідомий параметр: $1"
                return 2
                ;;
            *)
                if [ -z "$name" ]; then name="$1"; else
                    tm_err "Зайвий аргумент: $1"
                    return 2
                fi
                shift
                ;;
        esac
    done

    [ -n "$name" ] || {
        tm_err "Не вказано назву"
        return 2
    }
    [ -n "$from" ] || {
        tm_err "Не вказано базову палітру (--from)"
        return 2
    }

    [[ "$name" =~ ^[a-z0-9][a-z0-9-]*$ ]] || {
        tm_err "Назва має бути slug: a-z, 0-9, -"
        return 2
    }
    [[ "$from" =~ ^[a-z0-9][a-z0-9-]*$ ]] || {
        tm_err "Базова палітра має бути slug: a-z, 0-9, -"
        return 2
    }

    local src dst
    src="$(tm_palette_file "$from")"
    dst="$(tm_palette_file "$name")"

    [ -f "$src" ] || {
        tm_err "Базову палітру не знайдено: $from"
        return 1
    }
    [ -e "$dst" ] && {
        tm_err "Палітра вже існує: $name"
        return 1
    }

    cp -- "$src" "$dst" || {
        tm_err "Не вдалося скопіювати $src → $dst"
        return 1
    }
    local label="$name"
    if ! sed -i \
        -e "s/^THEME_SLUG=.*/THEME_SLUG=\"$name\"/" \
        -e "s/^THEME_LABEL=.*/THEME_LABEL=\"$label\"/" \
        -e "1,8s/^# Палітра:.*/# Палітра: $label (похідна від $from)/" \
        "$dst"; then
        rm -f -- "$dst"
        tm_err "Не вдалося оновити $dst"
        return 1
    fi
    tm_ok "Створено палітру: $dst"
    tm_info "Відредагуйте кольори та виконайте: theme apply $name"
}

main() {
    local cmd="${1:-help}"
    shift || true

    case "$cmd" in
        list) cmd_list ;;
        current) cmd_current ;;
        doctor) cmd_doctor ;;
        apply) cmd_apply "$@" ;;
        restore) cmd_restore "$@" ;;
        new) cmd_new "$@" ;;
        help | -h | --help) usage ;;
        *)
            tm_err "Невідома команда: $cmd"
            usage
            return 2
            ;;
    esac
}

main "$@"

#!/usr/bin/env bash
# ============================================================
# Спільні функції themes_manager
# ============================================================

# Шляхи та глобальний стан бібліотеки.
# Усі TM_* можна перевизначити змінними середовища (зручно для тестів).
TM_ROOT="${TM_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
TM_CONFIG_HOME="${TM_CONFIG_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}}"
TM_DATA_HOME="${TM_DATA_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}}"
TM_BACKUP_ROOT="${TM_BACKUP_ROOT:-$TM_ROOT/backups}"
TM_CURRENT_FILE="${TM_CURRENT_FILE:-$TM_ROOT/.current}"
TM_CHANGED_APPS=()

TM_DRY_RUN="${TM_DRY_RUN:-0}"
TM_RELOAD="${TM_RELOAD:-1}"
TM_FORCE="${TM_FORCE:-0}"
TM_BACKUP_DIR=""
TM_BACKUP_INDEX=""

# Кольори лише для інтерактивного термінала.
if [ -t 1 ]; then
    TM_C_RESET=$'\033[0m'
    TM_C_DIM=$'\033[2m'
    TM_C_RED=$'\033[31m'
    TM_C_GREEN=$'\033[32m'
    TM_C_YELLOW=$'\033[33m'
    TM_C_BLUE=$'\033[34m'
    TM_C_BOLD=$'\033[1m'
else
    TM_C_RESET=""
    TM_C_DIM=""
    TM_C_RED=""
    TM_C_GREEN=""
    TM_C_YELLOW=""
    TM_C_BLUE=""
    TM_C_BOLD=""
fi

# Єдині функції виводу. WARN/FAIL пишуться у stderr,
# щоб їх можна було відфільтрувати від звичайного журналу.
tm_log()  { printf '%s\n' "$*"; }
tm_info() { printf '%s[INFO]%s %s\n' "$TM_C_BLUE" "$TM_C_RESET" "$*"; }
tm_ok()   { printf '%s[ OK ]%s %s\n' "$TM_C_GREEN" "$TM_C_RESET" "$*"; }
tm_warn() { printf '%s[WARN]%s %s\n' "$TM_C_YELLOW" "$TM_C_RESET" "$*" >&2; }
tm_err()  { printf '%s[FAIL]%s %s\n' "$TM_C_RED" "$TM_C_RESET" "$*" >&2; }
tm_skip() { printf '%s[SKIP]%s %s\n' "$TM_C_DIM" "$TM_C_RESET" "$*"; }

# Завершує роботу з повідомленням про помилку.
tm_die() {
    tm_err "$*"
    exit 1
}

# Перевіряє, чи доступна команда в PATH.
tm_have() { command -v "$1" >/dev/null 2>&1; }

# Запам'ятовує додаток, який справді змінив файли в поточному запуску.
# Використовується для підсумку apply і best-effort reload.
tm_mark_changed() {
    local app="$1" item
    [ -n "$app" ] || return 0
    for item in "${TM_CHANGED_APPS[@]:-}"; do
        [ "$item" = "$app" ] && return 0
    done
    TM_CHANGED_APPS+=("$app")
}

# Створює каталог бекапу для поточного запуску.
# Структура: backups/<таймстемп>/{files/, manifest.txt, meta.txt, .index}
# У dry-run каталог не створюється.
tm_begin_run() {
    local stamp
    stamp="$(date +%Y-%m-%d_%H-%M-%S)"
    TM_BACKUP_DIR="$TM_BACKUP_ROOT/$stamp"

    if [ "$TM_DRY_RUN" = "1" ]; then
        return 0
    fi

    # Унікальність у межах однієї секунди.
    local n=1
    local base="$TM_BACKUP_DIR"
    while [ -e "$TM_BACKUP_DIR" ]; do
        TM_BACKUP_DIR="${base}_$n"
        n=$((n + 1))
    done

    mkdir -p "$TM_BACKUP_DIR/files"
    TM_BACKUP_INDEX="$TM_BACKUP_DIR/.index"
    : > "$TM_BACKUP_INDEX"
    printf 'date=%s\ntheme=%s\n' "$stamp" "${TM_THEME:-}" > "$TM_BACKUP_DIR/meta.txt"
    : > "$TM_BACKUP_DIR/manifest.txt"
}

# Зберігає копію наявного файлу перед зміною.
# Один файл бекапиться не більше одного разу за запуск.
tm_backup_file() {
    local path="$1" app="${2:-unknown}"

    [ "$TM_DRY_RUN" = "1" ] && return 0
    [ -n "$TM_BACKUP_DIR" ] || return 0
    [ -e "$path" ] || return 0
    [ -f "$path" ] || return 0

    # Один файл — один бекап за запуск.
    if grep -Fxq -- "$path" "$TM_BACKUP_INDEX" 2>/dev/null; then
        return 0
    fi

    local rel="${path#/}"
    mkdir -p "$TM_BACKUP_DIR/files/$(dirname "$rel")"
    cp -a -- "$path" "$TM_BACKUP_DIR/files/$rel"
    printf '%s\n' "$path" >> "$TM_BACKUP_INDEX"
    printf 'M\t%s\t%s\n' "$app" "$path" >> "$TM_BACKUP_DIR/manifest.txt"
}

# Фіксує у manifest.txt факт створення нового файлу (без копії),
# щоб restore міг його видалити.
tm_record_created() {
    local path="$1" app="${2:-unknown}"
    [ "$TM_DRY_RUN" = "1" ] && return 0
    [ -n "$TM_BACKUP_DIR" ] || return 0
    printf 'C\t%s\t%s\n' "$app" "$path" >> "$TM_BACKUP_DIR/manifest.txt"
}

# Записує вміст у файл атомарно.
# Використання: tm_write_file <path> <content> [app]
tm_write_file() {
    local path="$1" content="$2" app="${3:-unknown}"

    # Завжди рівно один фінальний новий рядок.
    content="${content%$'\n'}"
    content="$content"$'\n'

    if [ "$TM_DRY_RUN" = "1" ]; then
        if [ -f "$path" ] && [ "$(cat -- "$path")" = "${content%$'\n'}" ]; then
            return 0
        fi
        tm_mark_changed "$app"
        tm_log "${TM_C_BOLD}--- $path${TM_C_RESET}"
        diff -u --label "a/$path" --label "b/$path" \
            <(cat -- "$path" 2>/dev/null) <(printf '%s' "$content") || true
        return 0
    fi

    mkdir -p "$(dirname "$path")" || {
        tm_err "Не вдалося створити каталог для $path"
        return 1
    }

    local tmp
    tmp="$(mktemp "${path}.tm.XXXXXX")" || {
        tm_err "Не вдалося створити тимчасовий файл для $path"
        return 1
    }

    printf '%s' "$content" > "$tmp"

    if [ -f "$path" ]; then
        chmod --reference="$path" "$tmp" 2>/dev/null || true
        chown --reference="$path" "$tmp" 2>/dev/null || true
    else
        chmod 0644 "$tmp" 2>/dev/null || true
    fi

    # Незмінний вміст — не чіпаємо файл і не робимо бекап.
    if [ -f "$path" ] && cmp -s -- "$tmp" "$path"; then
        rm -f -- "$tmp"
        return 0
    fi

    if [ -f "$path" ]; then
        tm_backup_file "$path" "$app"
    else
        tm_record_created "$path" "$app"
    fi

    tm_mark_changed "$app"

    mv -f -- "$tmp" "$path" || {
        rm -f -- "$tmp"
        tm_err "Не вдалося записати $path"
        return 1
    }
    tm_log "  ${TM_C_GREEN}~${TM_C_RESET} $path"
}

# Коментує рядки, що відповідають regex, поза межами marker-блоку.
# Потрібно, щоб старі include/theme не конфліктували з новим блоком.
# Використання: tm_comment_lines <path> <regex> <begin> <end> [app]
tm_comment_lines() {
    local path="$1" regex="$2" begin="$3" end="$4" app="$5"
    local content

    [ -f "$path" ] || return 0
    content="$(awk -v re="$regex" -v b="$begin" -v e="$end" '
        $0 == b { inblk = 1 }
        inblk { print; if ($0 == e) inblk = 0; next }
        $0 ~ re && $0 !~ /^[[:space:]]*#/ { print "# " $0; next }
        { print }
    ' "$path")"

    tm_write_file "$path" "$content" "$app"
}

# Замінює перший рядок, що відповідає regex. Повертає 1, якщо не знайдено.
tm_replace_line() {
    local path="$1" regex="$2" replacement="$3" app="$4"
    local found

    [ -f "$path" ] || return 1

    found="$(awk -v re="$regex" -v rep="$replacement" '
        !done && $0 ~ re { print rep; done = 1; next }
        { print }
        END { exit(done ? 0 : 1) }
    ' "$path")" || return 1

    tm_write_file "$path" "$found" "$app"
}

# Замінює вміст між маркерами або додає блок у кінець файлу.
# Існуючі маркери зберігаються, вміст між ними перезаписується.
# Використання: tm_upsert_marker <path> <begin> <end> <block> [app]
tm_upsert_marker() {
    local path="$1" begin="$2" end="$3" block="$4" app="${5:-unknown}"
    local content=""

    if [ -f "$path" ] && grep -Fq -- "$begin" "$path"; then
        content="$(
            awk -v b="$begin" -v e="$end" -v blk="$block" '
                $0 == b { print; print blk; skip = 1; next }
                $0 == e { print; skip = 0; next }
                !skip { print }
            ' "$path"
        )"
    else
        content="$(cat -- "$path" 2>/dev/null)"
        if [ -n "$content" ]; then
            content="$content"$'\n\n'"$begin"$'\n'"$block"$'\n'"$end"
        else
            content="$begin"$'\n'"$block"$'\n'"$end"
        fi
    fi

    tm_write_file "$path" "$content" "$app"
}

# Замінює перший рядок, що відповідає regex.
# На відміну від tm_replace_line, не повертає помилку, якщо збігу немає.
# Залишено для сумісності; новий код має використовувати tm_replace_line.
# Використання: tm_edit_line <path> <regex> <replacement> [app]
tm_edit_line() {
    local path="$1" regex="$2" replacement="$3" app="${4:-unknown}"
    [ -f "$path" ] || return 1

    local content
    content="$(
        awk -v re="$regex" -v rep="$replacement" '
            !done && $0 ~ re { print rep; done = 1; next }
            { print }
        ' "$path"
    )"
    tm_write_file "$path" "$content" "$app"
}

# Перевіряє, чи назву додатка передано в --only.
# Порожній TM_ONLY означає «усі додатки».
tm_in_only() {
    local name="$1"
    [ -z "${TM_ONLY:-}" ] && return 0
    case ",$TM_ONLY," in
        *",$name,"*) return 0 ;;
        *) return 1 ;;
    esac
}

# Відновлює файли з бекапу за таймстемпом (або з найновішого).
# Примітка: CLI використовує cmd_restore зі скрипта theme; ця функція
# лишається для сумісності та відрізняється тим, що оновлює .current.
tm_restore() {
    local stamp="${1:-}"
    local dir

    if [ -n "$stamp" ]; then
        dir="$TM_BACKUP_ROOT/$stamp"
    else
        dir="$(find "$TM_BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort | tail -n 1)"
    fi

    [ -n "$dir" ] && [ -d "$dir" ] || tm_die "Бекапів не знайдено."
    [ -f "$dir/manifest.txt" ] || tm_die "У бекапі немає manifest.txt: $dir"

    tm_info "Відновлення з $dir"

    local kind app path rel
    while IFS=$'\t' read -r kind app path; do
        [ -n "$path" ] || continue
        rel="${path#/}"
        if [ "$kind" = "M" ]; then
            if [ -f "$dir/files/$rel" ]; then
                mkdir -p "$(dirname "$path")"
                cp -a -- "$dir/files/$rel" "$path"
                tm_ok "відновлено $path"
            else
                tm_warn "немає копії для $path"
            fi
        elif [ "$kind" = "C" ]; then
            if [ -e "$path" ]; then
                rm -f -- "$path"
                tm_ok "видалено створений $path"
            fi
        fi
    done < "$dir/manifest.txt"

    if [ -f "$dir/meta.txt" ]; then
        # shellcheck disable=SC1090
        . "$dir/meta.txt"
        if [ -n "${theme:-}" ]; then
            printf '%s\n' "$theme" > "$TM_CURRENT_FILE"
        fi
    fi

    tm_ok "Готово."
}

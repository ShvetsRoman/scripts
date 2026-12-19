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
# Каталог шаблонів, з яких рендеряться конфіги додатків.
TM_TEMPLATE_DIR="${TM_TEMPLATE_DIR:-$TM_ROOT/templates}"
TM_CHANGED_APPS=()

TM_DRY_RUN="${TM_DRY_RUN:-0}"
TM_RELOAD="${TM_RELOAD:-1}"
TM_FORCE="${TM_FORCE:-0}"
TM_NO_BACKUP="${TM_NO_BACKUP:-0}"
TM_BACKUP_DIR=""
TM_BACKUP_INDEX=""
# Скільки останніх бекапів зберігати. 0 — не видаляти нічого.
TM_BACKUP_KEEP="${TM_BACKUP_KEEP:-20}"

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
# У dry-run і з TM_NO_BACKUP=1 каталог не створюється.
tm_begin_run() {
    TM_BACKUP_DIR=""
    TM_BACKUP_INDEX=""

    if [ "$TM_DRY_RUN" = "1" ] || [ "$TM_NO_BACKUP" = "1" ]; then
        return 0
    fi

    local stamp
    stamp="$(date +%Y-%m-%d_%H-%M-%S)"
    TM_BACKUP_DIR="$TM_BACKUP_ROOT/$stamp"

    # Унікальність у межах однієї секунди.
    local n=1
    local base="$TM_BACKUP_DIR"
    while [ -e "$TM_BACKUP_DIR" ]; do
        TM_BACKUP_DIR="${base}_$n"
        n=$((n + 1))
    done

    mkdir -p "$TM_BACKUP_DIR/files" || {
        tm_err "Не вдалося створити каталог бекапу: $TM_BACKUP_DIR"
        return 1
    }
    TM_BACKUP_INDEX="$TM_BACKUP_DIR/.index"
    : > "$TM_BACKUP_INDEX" || {
        tm_err "Не вдалося створити індекс бекапу: $TM_BACKUP_INDEX"
        return 1
    }
    printf 'date=%s\ntheme=%s\n' "$stamp" "${TM_THEME:-}" > "$TM_BACKUP_DIR/meta.txt" || {
        tm_err "Не вдалося записати meta.txt у $TM_BACKUP_DIR"
        return 1
    }
    : > "$TM_BACKUP_DIR/manifest.txt" || {
        tm_err "Не вдалося створити manifest.txt у $TM_BACKUP_DIR"
        return 1
    }

    tm_prune_backups
}

# Видаляє найстаріші бекапи, якщо їх більше за TM_BACKUP_KEEP.
# Видаляються лише каталоги з іменем-таймстемпом усередині TM_BACKUP_ROOT,
# щоб випадково не зачепити сторонні дані.
tm_prune_backups() {
    local keep="${TM_BACKUP_KEEP:-20}" dirs=() dir i n
    case "$keep" in
        '' | *[!0-9]*)
            tm_warn "TM_BACKUP_KEEP має бути цілим числом: $keep"
            return 0
            ;;
    esac
    [ "$keep" -gt 0 ] || return 0
    [ -d "$TM_BACKUP_ROOT" ] || return 0

    while IFS= read -r dir; do
        [ -n "$dir" ] && dirs+=("$dir")
    done < <(
        find "$TM_BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null |
            grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2}(_[0-9]+)?$' |
            sort
    )

    n=${#dirs[@]}
    [ "$n" -gt "$keep" ] || return 0

    for ((i = 0; i < n - keep; i++)); do
        dir="$TM_BACKUP_ROOT/${dirs[i]}"
        [ "$dir" = "$TM_BACKUP_DIR" ] && continue
        rm -rf -- "$dir" || tm_warn "Не вдалося видалити старий бекап: $dir"
    done
}

# Зберігає копію наявного файлу перед зміною.
# Один файл бекапиться не більше одного разу за запуск.
tm_backup_file() {
    local path="$1" app="${2:-unknown}"

    [ "$TM_DRY_RUN" = "1" ] && return 0
    [ "$TM_NO_BACKUP" = "1" ] && return 0
    [ -n "$TM_BACKUP_DIR" ] || return 0
    [ -e "$path" ] || return 0
    [ -f "$path" ] || return 0

    # Один файл — один бекап за запуск.
    if grep -Fxq -- "$path" "$TM_BACKUP_INDEX" 2>/dev/null; then
        return 0
    fi

    local rel dir
    rel="${path#/}"
    dir="$TM_BACKUP_DIR/files/$(dirname "$rel")"
    mkdir -p "$dir" || {
        tm_err "Бекап: не вдалося створити $dir"
        return 1
    }
    cp -a -- "$path" "$TM_BACKUP_DIR/files/$rel" || {
        tm_err "Бекап: не вдалося скопіювати $path"
        return 1
    }
    printf '%s\n' "$path" >> "$TM_BACKUP_INDEX" || {
        tm_err "Бекап: не вдалося оновити індекс $TM_BACKUP_INDEX"
        return 1
    }
    printf 'M\t%s\t%s\n' "$app" "$path" >> "$TM_BACKUP_DIR/manifest.txt" || {
        tm_err "Бекап: не вдалося оновити manifest.txt"
        return 1
    }
}

# Фіксує у manifest.txt факт створення нового файлу (без копії),
# щоб restore міг його видалити.
tm_record_created() {
    local path="$1" app="${2:-unknown}"
    [ "$TM_DRY_RUN" = "1" ] && return 0
    [ "$TM_NO_BACKUP" = "1" ] && return 0
    [ -n "$TM_BACKUP_DIR" ] || return 0
    printf 'C\t%s\t%s\n' "$app" "$path" >> "$TM_BACKUP_DIR/manifest.txt" || {
        tm_err "Бекап: не вдалося оновити manifest.txt"
        return 1
    }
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

    printf '%s' "$content" > "$tmp" || {
        rm -f -- "$tmp"
        tm_err "Не вдалося записати тимчасовий файл для $path"
        return 1
    }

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
        tm_backup_file "$path" "$app" || {
            rm -f -- "$tmp"
            return 1
        }
    else
        tm_record_created "$path" "$app" || {
            rm -f -- "$tmp"
            return 1
        }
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

# Чи є рядок-маркер у файлі (крайні пробіли не враховуються).
tm_has_marker() {
    local path="$1" marker="$2"
    [ -f "$path" ] || return 1
    awk -v m="$marker" '
        { line = $0; sub(/^[ \t]+/, "", line); sub(/[ \t]+$/, "", line) }
        line == m { found = 1 }
        END { exit(found ? 0 : 1) }
    ' "$path"
}

# Замінює вміст між маркерами, зберігаючи решту файлу.
# Маркери порівнюються без крайніх пробілів.
# Якщо початковий маркер є, а кінцевого немає (або він стоїть вище),
# файл НЕ змінюється: краще відмовитись, ніж втратити частину конфігу.
# Використання: tm_replace_block <path> <begin> <end> <block> [app]
tm_replace_block() {
    local path="$1" begin="$2" end="$3" block="$4" app="${5:-unknown}"
    local content status

    [ -f "$path" ] || return 1

    content="$(awk -v b="$begin" -v e="$end" -v blk="$block" '
        function trim(s) {
            sub(/^[ \t]+/, "", s)
            sub(/[ \t]+$/, "", s)
            return s
        }
        {
            line = trim($0)
            if (!inblk && !found && line == b) {
                print $0
                print blk
                inblk = 1
                next
            }
            if (inblk) {
                if (line == e) {
                    inblk = 0
                    found = 1
                    print $0
                    next
                }
                buf[++n] = $0
                next
            }
            print
        }
        END {
            if (inblk) {
                # Кінцевого маркера немає — повертаємо файл як був.
                for (i = 1; i <= n; i++) print buf[i]
                exit 3
            }
        }
    ' "$path")"
    status=$?

    if [ "$status" -ne 0 ]; then
        tm_err "$path: немає кінцевого маркера «$end» після «$begin» — файл не змінено"
        return 1
    fi

    tm_write_file "$path" "$content" "$app"
}

# Замінює вміст між маркерами або додає блок у кінець файлу.
# Існуючі маркери зберігаються, вміст між ними перезаписується.
# Використання: tm_upsert_marker <path> <begin> <end> <block> [app]
tm_upsert_marker() {
    local path="$1" begin="$2" end="$3" block="$4" app="${5:-unknown}"
    local content=""

    if tm_has_marker "$path" "$begin"; then
        tm_replace_block "$path" "$begin" "$end" "$block" "$app"
        return
    fi

    content="$(cat -- "$path" 2>/dev/null)"
    if [ -n "$content" ]; then
        content="$content"$'\n\n'"$begin"$'\n'"$block"$'\n'"$end"
    else
        content="$begin"$'\n'"$block"$'\n'"$end"
    fi

    tm_write_file "$path" "$content" "$app"
}

# Замінює Lua-присвоєння таблиці (`local x = { ... }`) одним рядком.
# Глибина дужок враховується, тому вкладені таблиці не обривають заміну.
# Якщо закриваючої дужки немає — файл не змінюється і повертається 1.
# Використання: tm_lua_replace_assignment <path> <start-regex> <replacement> [app]
tm_lua_replace_assignment() {
    local path="$1" start="$2" replacement="$3" app="${4:-unknown}"
    local content status

    [ -f "$path" ] || return 1
    grep -qF -- "$replacement" "$path" 2>/dev/null && return 0

    content="$(awk -v re="$start" -v rep="$replacement" '
        function opens(s, t) { t = s; return gsub(/\{/, "", t) }
        function closes(s, t) { t = s; return gsub(/\}/, "", t) }
        !done && $0 ~ re {
            print rep
            depth = opens($0) - closes($0)
            done = 1
            if (depth <= 0) done = 2
            next
        }
        done == 1 {
            depth += opens($0) - closes($0)
            if (depth <= 0) done = 2
            next
        }
        { print }
        END { if (done == 1) exit 3 }
    ' "$path")"
    status=$?

    if [ "$status" -ne 0 ]; then
        tm_err "$path: не знайдено закриваючої дужки для «$replacement» — файл не змінено"
        return 1
    fi

    tm_write_file "$path" "$content" "$app"
}

# Встановлює ключ у конкретній TOML-секції.
# Якщо ключа немає — додає його в кінець секції; якщо секції немає —
# дописує секцію в кінець файлу.
# Використання: tm_toml_set <path> <section> <key-regex> <line> [app]
tm_toml_set() {
    local path="$1" section="$2" key_re="$3" line="$4" app="${5:-unknown}"
    local content

    [ -f "$path" ] || return 1

    content="$(awk -v sec="$section" -v kre="$key_re" -v val="$line" '
        function trim(s) {
            sub(/^[ \t]+/, "", s)
            sub(/[ \t]+$/, "", s)
            return s
        }
        trim($0) == "[" sec "]" {
            print
            ins = 1
            found = 1
            next
        }
        ins && trim($0) ~ /^\[/ {
            if (!done) {
                print val
                done = 1
            }
            ins = 0
            print
            next
        }
        ins && !done && $0 ~ kre {
            print val
            done = 1
            next
        }
        { print }
        END {
            if (!found) {
                if (NR > 0) print ""
                print "[" sec "]"
                print val
            } else if (ins && !done) {
                print val
            }
        }
    ' "$path")"

    tm_write_file "$path" "$content" "$app"
}


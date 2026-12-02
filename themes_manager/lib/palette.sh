#!/usr/bin/env bash
# ============================================================
# Робота з палітрами
# ============================================================

TM_PALETTE_DIR="${TM_PALETTE_DIR:-$TM_ROOT/palettes}"

# Повний перелік ключів, які зобов'язана містити кожна палітра.
# THEME_* — метадані, решта — кольори у форматі #RRGGBB.
TM_REQUIRED_KEYS=(
    THEME_LABEL THEME_SLUG THEME_MODE
    BG BG_ALT SURFACE SURFACE_ALT SURFACE_HIGH OVERLAY BORDER MUTED
    BG_DEEP BLACK RED_DARK
    FG FG_DIM FG_BRIGHT ON_ACCENT
    SELECTION_BG SELECTION_FG CURSOR CURSOR_TEXT URL
    ACCENT ACCENT_ALT RED ORANGE YELLOW GREEN CYAN BLUE PURPLE MAGENTA DARK_BLUE
    ANSI_BLACK ANSI_RED ANSI_GREEN ANSI_YELLOW ANSI_BLUE ANSI_MAGENTA ANSI_CYAN ANSI_WHITE
    ANSI_BRIGHT_BLACK ANSI_BRIGHT_RED ANSI_BRIGHT_GREEN ANSI_BRIGHT_YELLOW
    ANSI_BRIGHT_BLUE ANSI_BRIGHT_MAGENTA ANSI_BRIGHT_CYAN ANSI_BRIGHT_WHITE
    ACTIVE_BORDER INACTIVE_BORDER
    TAB_ACTIVE_BG TAB_ACTIVE_FG TAB_INACTIVE_BG TAB_INACTIVE_FG
    TAB_INACTIVE_HOVER_BG TAB_INACTIVE_HOVER_FG
)

# Перевіряє, що назва палітри є безпечним slug:
# лише a-z, 0-9 і дефіс, перший символ — не дефіс.
# Це водночас захищає від виходу за межі palettes/ через ../.
tm_valid_slug() {
    [[ "${1:-}" =~ ^[a-z0-9][a-z0-9-]*$ ]]
}

# Повертає шлях до файлу палітри за її slug-назвою.
tm_palette_file() {
    local name="$1"
    if ! tm_valid_slug "$name"; then
        tm_err "Некоректна назва палітри: $name"
        return 1
    fi
    printf '%s/%s.conf\n' "$TM_PALETTE_DIR" "$name"
}

# Друкує назви всіх наявних палітр (без розширення .conf).
tm_palette_list() {
    local f
    for f in "$TM_PALETTE_DIR"/*.conf; do
        [ -f "$f" ] || continue
        basename "$f" .conf
    done
}

# Перевіряє наявність усіх обов'язкових ключів, формат кольорів,
# коректність THEME_SLUG/THEME_MODE і попереджає про низький контраст.
# Повертає 0, якщо критичних помилок немає (попередження не блокують).
tm_palette_validate() {
    local name="$1" file
    file="$(tm_palette_file "$name")"

    if [ ! -f "$file" ]; then
        tm_err "Палітру не знайдено: $name"
        return 1
    fi

    local key val errors=0
    for key in "${TM_REQUIRED_KEYS[@]}"; do
        if ! grep -qE "^${key}=" "$file"; then
            tm_err "У палітрі $name відсутній ключ: $key"
            errors=$((errors + 1))
            continue
        fi

        val="$(grep -E "^${key}=" "$file" | head -n 1 | cut -d= -f2- | tr -d '"')"

        case "$key" in
            THEME_LABEL) continue ;;
            THEME_SLUG)
                [[ "$val" =~ ^[a-z0-9][a-z0-9-]*$ ]] || {
                    tm_err "Некоректний THEME_SLUG у $name: $val"
                    errors=$((errors + 1))
                }
                ;;
            THEME_MODE)
                case "$val" in
                    dark|light) ;;
                    *) tm_err "THEME_MODE має бути dark або light: $val"; errors=$((errors + 1)) ;;
                esac
                ;;
            *)
                [[ "$val" =~ ^#[0-9A-Fa-f]{6}$ ]] || {
                    tm_err "Некоректний колір $key у $name: $val"
                    errors=$((errors + 1))
                }
                ;;
        esac
    done

    # Контраст основного тексту до фону.
    local ratio
    ratio="$(tm_contrast_ratio "$(grep -E '^FG=' "$file" | cut -d= -f2 | tr -d '"')" \
                             "$(grep -E '^BG=' "$file" | cut -d= -f2 | tr -d '"')")"
    if [ -n "$ratio" ] && awk -v r="$ratio" 'BEGIN { exit !(r < 4.5) }'; then
        tm_warn "Контраст FG/BG у $name нижчий за 4.5: $ratio"
    fi

    [ "$errors" -eq 0 ]
}

# Обчислює контраст двох кольорів за WCAG (відношення 1..21).
# Використовується лише для попередження, коли FG/BG < 4.5.
tm_contrast_ratio() {
    local fg="$1" bg="$2"
    awk -v fg="$fg" -v bg="$bg" '
        function hex2dec(h,   i, c, v, n) {
            h = tolower(h); n = 0
            for (i = 1; i <= length(h); i++) {
                c = substr(h, i, 1)
                v = index("0123456789abcdef", c) - 1
                n = n * 16 + v
            }
            return n
        }
        function lum(h,   r, g, b, rr, gg, bb) {
            r = hex2dec(substr(h, 2, 2)) / 255
            g = hex2dec(substr(h, 4, 2)) / 255
            b = hex2dec(substr(h, 6, 2)) / 255
            rr = (r <= 0.03928) ? r / 12.92 : ((r + 0.055) / 1.055) ^ 2.4
            gg = (g <= 0.03928) ? g / 12.92 : ((g + 0.055) / 1.055) ^ 2.4
            bb = (b <= 0.03928) ? b / 12.92 : ((b + 0.055) / 1.055) ^ 2.4
            return 0.2126 * rr + 0.7152 * gg + 0.0722 * bb
        }
        BEGIN {
            l1 = lum(fg); l2 = lum(bg)
            if (l1 < l2) { t = l1; l1 = l2; l2 = t }
            printf "%.2f", (l1 + 0.05) / (l2 + 0.05)
        }
    '
}

# Валідовує палітру, підключає її як bash-файл і виставляє TM_THEME*.
# Саме після цього функції рендера бачать змінні теми.
tm_palette_load() {
    local name="$1" file
    file="$(tm_palette_file "$name")"

    tm_palette_validate "$name" || return 1

    # shellcheck disable=SC1090
    . "$file" || return 1

    if [ "$THEME_SLUG" != "$name" ]; then
        tm_err "THEME_SLUG ($THEME_SLUG) не збігається з іменем файлу ($name)"
        return 1
    fi

    TM_THEME="$name"
    TM_THEME_LABEL="$THEME_LABEL"
    TM_THEME_MODE="$THEME_MODE"
    TM_THEME_SLUG="$THEME_SLUG"
    return 0
}

# Друкує всі ключі палітри (рядки виду KEY=...), по одному на рядок.
tm_palette_keys() {
    local file="$1"
    grep -oE '^[A-Z][A-Z0-9_]*=' "$file" | tr -d '='
}

# Рендерить шаблон у рядок (без запису файлу).
tm_render_string() {
    local template="$1"
    local file content key val

    [ -f "$template" ] || {
        tm_err "Шаблон не знайдено: $template"
        return 1
    }

    file="$(tm_palette_file "$TM_THEME")"
    content="$(cat -- "$template")"

    while IFS= read -r key; do
        [ -n "$key" ] || continue
        val="$(grep -E "^${key}=" "$file" | head -n 1 | cut -d= -f2- | sed -e 's/^"//' -e 's/"$//')"
        content="${content//@${key}@/$val}"
    done < <(tm_palette_keys "$file")

    local unresolved
    unresolved="$(printf '%s\n' "$content" | grep -oE '@[A-Z][A-Z0-9_]*@' | sort -u | tr '\n' ' ')"
    if [ -n "$unresolved" ]; then
        tm_err "У шаблоні $template є незамінені змінні: $unresolved"
        return 1
    fi

    printf '%s\n' "$content"
}

# Рендерить шаблон, замінюючи @KEY@ на значення палітри.
# Використання: tm_render <template> <output> <app>
tm_render() {
    local template="$1" output="$2" app="${3:-unknown}"
    local content

    content="$(tm_render_string "$template")" || return 1
    tm_write_file "$output" "$content" "$app"
}

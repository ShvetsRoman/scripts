#!/usr/bin/env bash
# ============================================================
# Виявлення встановлених додатків і цільових конфігів
# ============================================================

# Повний перелік підтримуваних додатків у порядку застосування.
# Порядок впливає лише на журнал, не на результат.
TM_APPS=(
    bat eza fzf ghostty kitty luciole mc nvim
    starship superfile wezterm yazi zsh
)

# Повертає назву виконуваної команди для додатка
# (у більшості випадків збігається з назвою, але mc/superfile — ні).
tm_app_cmd() {
    case "$1" in
        mc) printf 'mc\n' ;;
        superfile) printf 'spf\n' ;;
        *) printf '%s\n' "$1" ;;
    esac
}

# Чи є команда додатка в PATH (додаток встановлено).
tm_app_cmd_available() {
    local cmd
    cmd="$(tm_app_cmd "$1")"
    command -v "$cmd" >/dev/null 2>&1
}

# Каталог конфігурації додатка.
# Враховуються змінні середовища, які підтримують самі додатки,
# щоб виявлення і запис завжди вказували на один і той самий шлях.
tm_app_config_dir() {
    case "$1" in
        bat) printf '%s\n' "${BAT_CONFIG_DIR:-$TM_CONFIG_HOME/bat}" ;;
        eza) printf '%s\n' "${EZA_CONFIG_DIR:-$TM_CONFIG_HOME/eza}" ;;
        kitty) printf '%s\n' "${KITTY_CONFIG_DIRECTORY:-$TM_CONFIG_HOME/kitty}" ;;
        starship) printf '%s\n' "$(dirname -- "${STARSHIP_CONFIG:-$TM_CONFIG_HOME/starship/starship.toml}")" ;;
        zsh) printf '%s\n' "${ZSH_CONFIG_DIR:-$TM_CONFIG_HOME/zsh}" ;;
        *) printf '%s/%s\n' "$TM_CONFIG_HOME" "$1" ;;
    esac
}

# Головний файл конфігурації, наявність якого означає «додаток налаштований».
tm_app_config_file() {
    local app="$1" dir
    dir="$(tm_app_config_dir "$app")" || return 1

    case "$app" in
        bat) printf '%s/config\n' "$dir" ;;
        eza) printf '%s/theme.yml\n' "$dir" ;;
        fzf) printf '%s/fzf.zsh\n' "$dir" ;;
        ghostty) printf '%s/config.ghostty\n' "$dir" ;;
        kitty) printf '%s/kitty.conf\n' "$dir" ;;
        luciole) printf '%s/colors.toml\n' "$dir" ;;
        mc) printf '%s/ini\n' "$dir" ;;
        nvim) printf '%s/init.lua\n' "$dir" ;;
        starship) printf '%s\n' "${STARSHIP_CONFIG:-$dir/starship.toml}" ;;
        superfile) printf '%s/config.toml\n' "$dir" ;;
        wezterm) printf '%s/wezterm.lua\n' "$dir" ;;
        yazi) printf '%s/theme.toml\n' "$dir" ;;
        zsh) printf '%s/.zshrc\n' "$dir" ;;
    esac
}

# Додаток вважається виявленим, якщо існує його каталог і головний файл.
tm_app_detected() {
    local app="$1" dir file
    dir="$(tm_app_config_dir "$app")"
    file="$(tm_app_config_file "$app")"

    [ -d "$dir" ] && [ -f "$file" ]
}

# Друкує стан кожного додатка: OK / WARN / SKIP.
# WARN — команда є, але конфіг не знайдено; SKIP — додаток не встановлено.
tm_detect_all() {
    local app
    for app in "${TM_APPS[@]}"; do
        if tm_app_detected "$app"; then
            printf '%-10s OK   %s\n' "$app" "$(tm_app_config_file "$app")"
        elif tm_app_cmd_available "$app"; then
            printf '%-10s WARN команда є, конфіг відсутній: %s\n' "$app" "$(tm_app_config_file "$app")"
        else
            printf '%-10s SKIP не встановлено\n' "$app"
        fi
    done
}

# Перетворює рядок --only ("kitty,ghostty") у список додатків.
# Порожній --only означає всі додатки з TM_APPS.
tm_resolve_apps() {
    local only="$1" app
    if [ -z "$only" ]; then
        printf '%s\n' "${TM_APPS[@]}"
        return
    fi

    local IFS=','
    for app in $only; do
        app="$(printf '%s' "$app" | tr -d ' ')"
        printf '%s\n' "$app"
    done
}

# Чи належить назва до списку підтримуваних додатків.
tm_is_known_app() {
    local needle="$1" app
    for app in "${TM_APPS[@]}"; do
        [ "$app" = "$needle" ] && return 0
    done
    return 1
}

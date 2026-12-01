#!/usr/bin/env bash
# ============================================================
# Виявлення встановлених додатків і цільових конфігів
# ============================================================

# Повний перелік підтримуваних додатків у порядку застосування.
# Порядок впливає лише на журнал, не на результат.
TM_APPS=(
    bat eza fzf ghostty kitty luciole mc nvim
    starship opencode superfile wezterm yazi zsh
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

# Каталог конфігурації додатка всередині $TM_CONFIG_HOME.
tm_app_config_dir() {
    printf '%s/%s\n' "$TM_CONFIG_HOME" "$1"
}

# Головний файл конфігурації, наявність якого означає «додаток налаштований».
tm_app_config_file() {
    local app="$1" dir
    dir="$(tm_app_config_dir "$app")"

    case "$app" in
        bat) printf '%s/config\n' "$dir" ;;
        eza) printf '%s/theme.yml\n' "$dir" ;;
        fzf) printf '%s/fzf.zsh\n' "$dir" ;;
        ghostty) printf '%s/config.ghostty\n' "$dir" ;;
        kitty) printf '%s/kitty.conf\n' "$dir" ;;
        luciole) printf '%s/colors.toml\n' "$dir" ;;
        mc) printf '%s/ini\n' "$dir" ;;
        nvim) printf '%s/init.lua\n' "$dir" ;;
        starship) printf '%s/starship.toml\n' "$dir" ;;
        opencode) printf '%s/cli.json\n' "$dir" ;;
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

# Перелік шляхів, які змінює адаптер (для документації/діагностики).
# Кілька шляхів розділені символом |.
tm_app_targets() {
    local app="$1" dir
    dir="$(tm_app_config_dir "$app")"

    case "$app" in
        bat) printf '%s/themes\n' "$dir" ;;
        eza) printf '%s/theme.yml\n' "$dir" ;;
        fzf) printf '%s/fzf.zsh\n' "$dir" ;;
        ghostty) printf '%s/themes\n' "$dir" ;;
        kitty) printf '%s/themes\n' "$dir" ;;
        luciole) printf '%s/colors.toml\n' "$dir" ;;
        mc) printf '%s|%s\n' "$dir/ini" "$TM_DATA_HOME/mc/skins" ;;
        nvim) printf '%s/lua/config/palette.lua|%s/colors|%s/lua/plugins/colorscheme.lua\n' "$dir" "$dir" "$dir" ;;
        starship) printf '%s/starship.toml\n' "$dir" ;;
        opencode) printf '%s/cli.json|%s/themes\n' "$dir" "$dir" ;;
        superfile) printf '%s/config.toml|%s/theme\n' "$dir" "$dir" ;;
        wezterm) printf '%s/colors.lua|%s/appearance.lua\n' "$dir" "$dir" ;;
        yazi) printf '%s/theme.toml|%s/flavors\n' "$dir" "$dir" ;;
        zsh) printf '%s/plugins.zsh|%s/colors.zsh\n' "$dir" "$dir" ;;
    esac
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

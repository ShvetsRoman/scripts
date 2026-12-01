#!/usr/bin/env bash
# ============================================================
# Адаптери файлових менеджерів: luciole, mc, yazi, superfile
# ============================================================

# luciole: повністю генерує colors.toml з шаблону.
tm_apply_luciole() {
    local dir
    dir="$TM_CONFIG_HOME/luciole"
    tm_render "$TM_ROOT/templates/luciole/colors.toml" "$dir/colors.toml" luciole
}

# mc: генерує skin у $TM_DATA_HOME/mc/skins і вибирає його в ini.
# Якщо рядка skin= немає, він додається у секцію [Midnight-Commander].
tm_apply_mc() {
    local config skins skin slug content
    config="$TM_CONFIG_HOME/mc/ini"
    skins="${TM_MC_SKINS_DIR:-$TM_DATA_HOME/mc/skins}"
    slug="themes-manager-$TM_THEME_SLUG"
    skin="$skins/$slug.ini"

    mkdir -p "$skins" 2>/dev/null || true
    tm_render "$TM_ROOT/templates/mc/skin.ini" "$skin" mc || return 1

    [ -f "$config" ] || { tm_skip "mc: немає $config"; return 0; }

    if ! tm_replace_line "$config" '^skin=' "skin=$slug" mc; then
        content="$(awk -v s="skin=$slug" '
            { print }
            /^\[Midnight-Commander\]/ && !done { print s; done = 1 }
        ' "$config")"
        tm_write_file "$config" "$content" mc || return 1
    fi
}

# yazi: генерує flavor у flavors/<slug>.yazi і вмикає його
# через секцію [flavor] у theme.toml (створює її за потреби).
tm_apply_yazi() {
    local dir slug flavor theme
    dir="$TM_CONFIG_HOME/yazi"
    slug="themes-manager-$TM_THEME_SLUG"
    flavor="$dir/flavors/$slug.yazi/flavor.toml"
    theme="$dir/theme.toml"

    tm_render "$TM_ROOT/templates/yazi/flavor.toml" "$flavor" yazi || return 1

    if [ ! -f "$theme" ]; then
        tm_write_file "$theme" "[flavor]
dark = \"$slug\"" yazi
        return 0
    fi

    if ! grep -q '^\[flavor\]' "$theme"; then
        local content
        content="$(cat -- "$theme")"$'\n\n[flavor]\n'"dark = \"$slug\""
        tm_write_file "$theme" "$content" yazi
    elif ! tm_replace_line "$theme" '^dark[[:space:]]*=' "dark = \"$slug\"" yazi; then
        local content
        content="$(cat -- "$theme")"$'\n'"dark = \"$slug\""
        tm_write_file "$theme" "$content" yazi
    fi
}

# superfile: генерує theme/<slug>.toml і прописує theme = "<slug>"
# у config.toml. Без config.toml додаток пропускається.
tm_apply_superfile() {
    local dir config slug
    dir="$TM_CONFIG_HOME/superfile"
    config="$dir/config.toml"
    slug="themes-manager-$TM_THEME_SLUG"

    tm_render "$TM_ROOT/templates/superfile/theme.toml" "$dir/theme/$slug.toml" superfile || return 1

    [ -f "$config" ] || { tm_skip "superfile: немає $config"; return 0; }

    if ! tm_replace_line "$config" '^theme[[:space:]]*=' "theme = \"$slug\"" superfile; then
        local content
        content="theme = \"$slug\""$'\n'"$(cat -- "$config")"
        tm_write_file "$config" "$content" superfile
    fi
}

#!/usr/bin/env bash
# ============================================================
# Адаптери файлових менеджерів: luciole, mc, yazi, superfile
# ============================================================

# luciole: повністю генерує colors.toml з шаблону.
tm_apply_luciole() {
    local dir
    dir="$(tm_app_config_dir luciole)"
    tm_render "$TM_ROOT/templates/luciole/colors.toml" "$dir/colors.toml" luciole
}

# mc: генерує skin у $TM_DATA_HOME/mc/skins і вибирає його в ini.
# Якщо рядка skin= немає, він додається у секцію [Midnight-Commander].
tm_apply_mc() {
    local config skins skin slug content
    config="$(tm_app_config_file mc)"
    skins="${TM_MC_SKINS_DIR:-$TM_DATA_HOME/mc/skins}"
    slug="themes-manager-$TM_THEME_SLUG"
    skin="$skins/$slug.ini"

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
    dir="$(tm_app_config_dir yazi)"
    slug="themes-manager-$TM_THEME_SLUG"
    flavor="$dir/flavors/$slug.yazi/flavor.toml"
    theme="$(tm_app_config_file yazi)"

    tm_render "$TM_ROOT/templates/yazi/flavor.toml" "$flavor" yazi || return 1

    if [ ! -f "$theme" ]; then
        tm_write_file "$theme" "[flavor]" yazi || return 1
    fi

    # Ключ dark змінюється саме в секції [flavor], а не в першому
    # однойменному рядку файлу.
    tm_toml_set "$theme" "flavor" '^[[:space:]]*dark[[:space:]]*=' \
        "dark = \"$slug\"" yazi || return 1
}

# superfile: генерує theme/<slug>.toml і прописує theme = "<slug>"
# у config.toml. Без config.toml додаток пропускається.
tm_apply_superfile() {
    local dir config slug
    dir="$(tm_app_config_dir superfile)"
    config="$(tm_app_config_file superfile)"
    slug="themes-manager-$TM_THEME_SLUG"

    tm_render "$TM_ROOT/templates/superfile/theme.toml" "$dir/theme/$slug.toml" superfile || return 1

    [ -f "$config" ] || { tm_skip "superfile: немає $config"; return 0; }

    # Ключ theme у superfile лежить у корені config.toml.
    if ! tm_replace_line "$config" '^theme[[:space:]]*=' "theme = \"$slug\"" superfile; then
        local content
        content="theme = \"$slug\""$'\n'"$(cat -- "$config")"
        tm_write_file "$config" "$content" superfile || return 1
    fi
}

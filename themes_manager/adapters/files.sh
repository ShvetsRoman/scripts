#!/usr/bin/env bash
# ============================================================
# Адаптери файлових менеджерів: luciole, mc, yazi, superfile
# ============================================================

# luciole: повністю генерує colors.toml з шаблону.
tm_apply_luciole() {
    local dir template colors_file
    # Каталог конфігу та цільовий файл кольорів luciole.
    dir="$(tm_app_config_dir luciole)"
    colors_file="$dir/colors.toml"
    # Шаблон конфігу luciole у каталозі templates.
    template="$TM_TEMPLATE_DIR/luciole/colors.toml"

    tm_render "$template" "$colors_file" luciole
}

# mc: генерує skin у $TM_DATA_HOME/mc/skins і вибирає його в ini.
# Якщо рядка skin= немає, він додається у секцію [Midnight-Commander].
tm_apply_mc() {
    local dir config skins skin slug content template
    # Файл ini та каталог скінів mc.
    config="$(tm_app_config_file mc)"
    skins="${TM_MC_SKINS_DIR:-$TM_DATA_HOME/mc/skins}"
    slug="themes-manager-$TM_THEME_SLUG"
    # Згенерований скін і його шаблон.
    skin="$skins/$slug.ini"
    template="$TM_TEMPLATE_DIR/mc/skin.ini"

    tm_render "$template" "$skin" mc || return 1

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
    local dir slug flavor config template
    # Каталог конфігу yazi і файл theme.toml.
    dir="$(tm_app_config_dir yazi)"
    slug="themes-manager-$TM_THEME_SLUG"
    config="$(tm_app_config_file yazi)"
    # Згенерований flavor і його шаблон.
    flavor="$dir/flavors/$slug.yazi/flavor.toml"
    template="$TM_TEMPLATE_DIR/yazi/flavor.toml"

    tm_render "$template" "$flavor" yazi || return 1

    if [ ! -f "$config" ]; then
        tm_write_file "$config" "[flavor]" yazi || return 1
    fi

    # Ключ dark змінюється саме в секції [flavor], а не в першому
    # однойменному рядку файлу.
    tm_toml_set "$config" "flavor" '^[[:space:]]*dark[[:space:]]*=' \
        "dark = \"$slug\"" yazi || return 1
}

# superfile: генерує theme/<slug>.toml і прописує theme = "<slug>"
# у config.toml. Без config.toml додаток пропускається.
tm_apply_superfile() {
    local dir config slug theme_file template
    # Каталог конфігу та файл config.toml superfile.
    dir="$(tm_app_config_dir superfile)"
    config="$(tm_app_config_file superfile)"
    slug="themes-manager-$TM_THEME_SLUG"
    # Згенерована тема і її шаблон.
    theme_file="$dir/theme/$slug.toml"
    template="$TM_TEMPLATE_DIR/superfile/theme.toml"

    tm_render "$template" "$theme_file" superfile || return 1

    [ -f "$config" ] || { tm_skip "superfile: немає $config"; return 0; }

    # Ключ theme у superfile лежить у корені config.toml.
    if ! tm_replace_line "$config" '^theme[[:space:]]*=' "theme = \"$slug\"" superfile; then
        local content
        content="theme = \"$slug\""$'\n'"$(cat -- "$config")"
        tm_write_file "$config" "$content" superfile || return 1
    fi
}

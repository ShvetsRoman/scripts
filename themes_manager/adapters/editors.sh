#!/usr/bin/env bash
# ============================================================
# Адаптери редакторів: nvim, opencode
# ============================================================

# Замінює вбудовану таблицю `local X = { ... }` на готовий рядок
# (зазвичай `local X = require("config.palette")`).
# Якщо заміна вже є у файлі — нічого не робить.
# Використання: tm_nvim_replace_table <file> <regex-початку> <заміна>
tm_nvim_replace_table() {
    local file="$1" start="$2" replacement="$3"

    [ -f "$file" ] || return 1
    tm_lua_replace_assignment "$file" "$start" "$replacement" nvim
}

# Neovim: генерує lua/config/palette.lua і colors/themes-manager-<slug>.lua,
# замінює локальні таблиці кольорів на require("config.palette")
# і підключає тему в init.lua.
# Підтримуються обидві структури плагінів:
#   нова — lua/plugins/ui/ui.lua, lua/plugins/ui/bufferline.lua;
#   стара — lua/plugins/ui.lua, lua/plugins/bufferline.lua.
# Прозорість регулюється vim.g.transparent_background в options.lua.
tm_apply_nvim() {
    local dir slug begin end file
    dir="$(tm_app_config_dir nvim)"
    slug="themes-manager-$TM_THEME_SLUG"
    begin="-- >>> themes_manager >>>"
    end="-- <<< themes_manager <<<"

    [ -d "$dir" ] || {
        tm_skip "nvim: немає $dir"
        return 0
    }

    tm_render "$TM_ROOT/templates/nvim/palette.lua" "$dir/lua/config/palette.lua" nvim || return 1
    tm_render "$TM_ROOT/templates/nvim/colors.lua" "$dir/colors/$slug.lua" nvim || return 1

    if [ -f "$dir/lua/config/float_appearance.lua" ]; then
        tm_nvim_replace_table "$dir/lua/config/float_appearance.lua" \
            '^local palette = [{]' 'local palette = require("config.palette")' || return 1
    fi

    for file in \
        "$dir/lua/plugins/ui/ui.lua" \
        "$dir/lua/plugins/ui.lua"; do
        [ -f "$file" ] || continue
        tm_nvim_replace_table "$file" \
            '^local colors = [{]' 'local colors = require("config.palette")' || return 1
    done

    for file in \
        "$dir/lua/plugins/ui/bufferline.lua" \
        "$dir/lua/plugins/bufferline.lua"; do
        [ -f "$file" ] || continue
        tm_nvim_replace_table "$file" \
            '^local colors = [{]' 'local colors = require("config.palette")' || return 1
    done

    tm_upsert_marker "$dir/init.lua" "$begin" "$end" \
        "vim.cmd.colorscheme(\"$slug\")" nvim || return 1
}

# opencode: генерує JSON-тему, перевіряє її через jq (якщо є)
# і прописує назву теми в cli.json. Без jq тема лишається,
# але cli.json не оновлюється (WARN, не помилка).
tm_apply_opencode() {
    local dir config name theme_file tmp
    dir="$(tm_app_config_dir opencode)"
    config="$(tm_app_config_file opencode)"
    name="themes-manager-$TM_THEME_SLUG"
    theme_file="$dir/themes/$name.json"

    tm_render "$TM_ROOT/templates/opencode/theme.json" "$theme_file" opencode || return 1

    if tm_have jq; then
        if ! jq -e . "$theme_file" >/dev/null 2>&1; then
            tm_err "opencode: невалідний JSON теми"
            return 1
        fi
    fi

    [ -d "$dir" ] || {
        tm_skip "opencode: немає $dir"
        return 0
    }

    if ! tm_have jq; then
        tm_warn "opencode: немає jq, cli.json не оновлено"
        return 0
    fi

    if [ ! -f "$config" ]; then
        tm_write_file "$config" "{}" opencode || return 1
    fi

    tmp="$(jq --arg n "$name" --arg m "$TM_THEME_MODE" '
        .theme = ((.theme // {}) | .name = $n | .mode = $m)
    ' "$config" 2>/dev/null)" || {
        tm_err "opencode: не вдалося оновити $config"
        return 1
    }

    tm_write_file "$config" "$tmp" opencode || return 1
}

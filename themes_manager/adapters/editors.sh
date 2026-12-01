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
    local content

    [ -f "$file" ] || return 1
    grep -qF "$replacement" "$file" 2>/dev/null && return 0

    content="$(awk -v re="$start" -v rep="$replacement" '
        $0 ~ re && !done { print rep; skip = 1; done = 1; next }
        skip && /^\}/ { skip = 0; next }
        skip { next }
        { print }
    ' "$file")"

    tm_write_file "$file" "$content" nvim
}

# Neovim: генерує lua/config/palette.lua і colors/themes-manager-<slug>.lua,
# замінює локальні таблиці кольорів на require("config.palette"),
# створює порожній plugins/colorscheme.lua і підключає тему в init.lua.
# Прозорість регулюється vim.g.transparent_background в options.lua.
tm_apply_nvim() {
    local dir slug begin end content
    dir="$TM_CONFIG_HOME/nvim"
    slug="themes-manager-$TM_THEME_SLUG"
    begin="-- >>> themes_manager >>>"
    end="-- <<< themes_manager <<<"

    [ -d "$dir" ] || {
        tm_skip "nvim: немає $dir"
        return 0
    }

    tm_render "$TM_ROOT/templates/nvim/palette.lua" "$dir/lua/config/palette.lua" nvim || return 1
    tm_render "$TM_ROOT/templates/nvim/colors.lua" "$dir/colors/$slug.lua" nvim || return 1

    tm_nvim_replace_table "$dir/lua/config/float_appearance.lua" \
        '^local palette = [{]' 'local palette = require("config.palette")'

    tm_nvim_replace_table "$dir/lua/plugins/ui.lua" \
        '^local colors = [{]' 'local colors = require("config.palette")'
    if [ -f "$dir/lua/plugins/ui.lua" ]; then
        content="$(cat -- "$dir/lua/plugins/ui.lua")"
        content="${content/fg = \"#D8DEE9\"/fg = colors.fg}"
        content="${content/bg = \"#3B4252\"/bg = colors.status_bg}"
        tm_write_file "$dir/lua/plugins/ui.lua" "$content" nvim
    fi

    tm_nvim_replace_table "$dir/lua/plugins/bufferline.lua" \
        '^local colors = [{]' 'local colors = require("config.palette")'

    tm_write_file "$dir/lua/plugins/colorscheme.lua" \
        "-- Згенеровано themes_manager: тема завантажується з init.lua
return {}" nvim

    tm_upsert_marker "$dir/init.lua" "$begin" "$end" \
        "vim.cmd.colorscheme(\"$slug\")" nvim
}

# opencode: генерує JSON-тему, перевіряє її через jq (якщо є)
# і прописує назву теми в cli.json. Без jq тема лишається,
# але cli.json не оновлюється (WARN, не помилка).
tm_apply_opencode() {
    local dir config name theme_file tmp
    dir="$TM_CONFIG_HOME/opencode"
    config="$dir/cli.json"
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

    tmp="$(jq --arg n "$name" '.theme = {name: $n, mode: "dark"}' "$config" 2>/dev/null)" || {
        tm_err "opencode: не вдалося оновити $config"
        return 1
    }

    tm_write_file "$config" "$tmp" opencode
}

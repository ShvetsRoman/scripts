#!/usr/bin/env bash
# ============================================================
# Адаптери редакторів: nvim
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
#   нова — lua/plugins/ui/lualine.lua, lua/plugins/ui/bufferline.lua;
#   стара — lua/plugins/ui.lua, lua/plugins/bufferline.lua.
# Прозорість регулюється vim.g.transparent_background в options.lua.
tm_apply_nvim() {
    local dir slug begin end file
    local palette_template colors_template palette_file colors_file
    local init_file highlights_file
    local lualine_new ui_old bufferline_new bufferline_old

    # Каталог конфігу Neovim і маркери його блоку в init.lua.
    dir="$(tm_app_config_dir nvim)"
    slug="themes-manager-$TM_THEME_SLUG"
    begin="-- >>> themes_manager >>>"
    end="-- <<< themes_manager <<<"

    [ -d "$dir" ] || {
        tm_skip "nvim: немає $dir"
        return 0
    }

    # Шаблони та згенеровані файли палітри й кольорової схеми.
    palette_template="$TM_TEMPLATE_DIR/nvim/palette.lua"
    colors_template="$TM_TEMPLATE_DIR/nvim/colors.lua"
    palette_file="$dir/lua/config/palette.lua"
    colors_file="$dir/colors/$slug.lua"
    # Файл із підсвічуванням плаваючих вікон і головний init.lua.
    highlights_file="$dir/lua/config/highlights.lua"
    init_file="$dir/init.lua"
    # Файли конфігурації плагінів: нова й стара структури.
    lualine_new="$dir/lua/plugins/ui/lualine.lua"
    ui_old="$dir/lua/plugins/ui.lua"
    bufferline_new="$dir/lua/plugins/ui/bufferline.lua"
    bufferline_old="$dir/lua/plugins/bufferline.lua"

    tm_render "$palette_template" "$palette_file" nvim || return 1
    tm_render "$colors_template" "$colors_file" nvim || return 1

    if [ -f "$highlights_file" ]; then
        tm_nvim_replace_table "$highlights_file" \
            '^local palette = [{]' 'local palette = require("config.palette")' || return 1
    fi

    for file in "$lualine_new" "$ui_old"; do
        [ -f "$file" ] || continue
        tm_nvim_replace_table "$file" \
            '^local colors = [{]' 'local colors = require("config.palette")' || return 1
    done

    for file in "$bufferline_new" "$bufferline_old"; do
        [ -f "$file" ] || continue
        tm_nvim_replace_table "$file" \
            '^local colors = [{]' 'local colors = require("config.palette")' || return 1
    done

    tm_upsert_marker "$init_file" "$begin" "$end" \
        "vim.cmd.colorscheme(\"$slug\")" nvim || return 1
}

#!/usr/bin/env bash
# ============================================================
# Адаптери редакторів: nvim
# ============================================================

# Neovim: генерує lua/config/palette.lua і colors/themes-manager-<slug>.lua
# та підключає тему в init.lua.
# Рукописні файли конфігурації (highlights.lua, lualine.lua, bufferline.lua
# тощо) генератор НЕ змінює: вони самі підключають палітру через
# require("config.palette"), тому перейменування чи розділення файлів
# не ламає генератор.
# Прозорість регулюється vim.g.transparent_background в options.lua.
tm_apply_nvim() {
    local dir slug begin end
    local palette_template colors_template palette_file colors_file
    local init_file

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
    # Головний init.lua, у який додається блок підключення теми.
    init_file="$dir/init.lua"

    tm_render "$palette_template" "$palette_file" nvim || return 1
    tm_render "$colors_template" "$colors_file" nvim || return 1

    tm_upsert_marker "$init_file" "$begin" "$end" \
        "vim.cmd.colorscheme(\"$slug\")" nvim || return 1
}

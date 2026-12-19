#!/usr/bin/env bash
# ============================================================
# Адаптери терміналів: kitty, ghostty, wezterm
# ============================================================

# kitty: рендерить окремий theme.conf і підключає його через marker-блок.
# Старі include тем коментуються, щоб не перекривали нову.
tm_apply_kitty() {
    local dir config theme_file slug begin end template include_rel
    # Каталог конфігу kitty та файл kitty.conf.
    dir="$(tm_app_config_dir kitty)"
    config="$(tm_app_config_file kitty)"
    slug="themes-manager-$TM_THEME_SLUG"
    begin="# >>> themes_manager >>>"
    end="# <<< themes_manager <<<"
    # Відносний шлях include у kitty.conf, згенерована тема і її шаблон.
    include_rel="themes/$slug.conf"
    theme_file="$dir/$include_rel"
    template="$TM_TEMPLATE_DIR/kitty/theme.conf"

    tm_render "$template" "$theme_file" kitty || return 1

    if [ ! -f "$config" ]; then
        tm_write_file "$config" "" kitty || return 1
    fi

    if ! grep -qF "$begin" "$config" 2>/dev/null; then
        tm_comment_lines "$config" '^[[:space:]]*include[[:space:]]+themes/' "$begin" "$end" kitty || return 1
    fi

    tm_upsert_marker "$config" "$begin" "$end" "include $include_rel" kitty || return 1
}

# ghostty: аналогічно kitty, але підключає тему рядком theme = <slug>.
tm_apply_ghostty() {
    local dir config theme_file slug begin end template theme_rel
    # Каталог конфігу ghostty та файл config.ghostty.
    dir="$(tm_app_config_dir ghostty)"
    config="$(tm_app_config_file ghostty)"
    slug="themes-manager-$TM_THEME_SLUG"
    begin="# >>> themes_manager >>>"
    end="# <<< themes_manager <<<"
    # Відносний шлях файлу теми, згенерована тема і її шаблон.
    theme_rel="themes/$slug"
    theme_file="$dir/$theme_rel"
    template="$TM_TEMPLATE_DIR/ghostty/theme"

    tm_render "$template" "$theme_file" ghostty || return 1

    if [ ! -f "$config" ]; then
        tm_write_file "$config" "" ghostty || return 1
    fi

    if ! grep -qF "$begin" "$config" 2>/dev/null; then
        tm_comment_lines "$config" '^[[:space:]]*theme[[:space:]]*=' "$begin" "$end" ghostty || return 1
    fi

    tm_upsert_marker "$config" "$begin" "$end" "theme = $slug" ghostty || return 1
}

# Одноразова міграція appearance.lua: вбудований блок appearance.colors
# замінюється на require("colors"), а захардкожені кольори tab bar —
# на посилання на згенеровану палітру. Повторний запуск безпечний.
tm_wezterm_refactor_appearance() {
    local file="$1" content

    [ -f "$file" ] || return 0
    grep -q 'require("colors")' "$file" 2>/dev/null && return 0

    tm_lua_replace_assignment "$file" '^appearance\.colors[[:space:]]*=[[:space:]]*\{' \
        'appearance.colors = require("colors")' wezterm || return 1

    content="$(cat -- "$file")"

    content="${content/local bg, fg/local c = require(\"colors\").tab_bar
	local bg, fg}"
    content="${content/bg, fg = \"#88C0D0\", \"#2E3440\"/bg, fg = c.active_tab.bg_color, c.active_tab.fg_color}"
    content="${content/bg, fg = \"#434C5E\", \"#ECEFF4\"/bg, fg = c.inactive_tab_hover.bg_color, c.inactive_tab_hover.fg_color}"
    content="${content/bg, fg = \"#3B4252\", \"#D8DEE9\"/bg, fg = c.inactive_tab.bg_color, c.inactive_tab.fg_color}"

    tm_write_file "$file" "$content" wezterm || return 1
}

# wezterm: генерує colors.lua і за потреби мігрує appearance.lua.
tm_apply_wezterm() {
    local dir colors_file appearance_file template
    # Каталог конфігу wezterm, згенерований colors.lua і appearance.lua.
    dir="$(tm_app_config_dir wezterm)"
    colors_file="$dir/colors.lua"
    appearance_file="$dir/appearance.lua"
    # Шаблон colors.lua.
    template="$TM_TEMPLATE_DIR/wezterm/colors.lua"

    tm_render "$template" "$colors_file" wezterm || return 1

    if [ -f "$appearance_file" ]; then
        tm_wezterm_refactor_appearance "$appearance_file" || return 1
    fi
}

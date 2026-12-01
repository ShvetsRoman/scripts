#!/usr/bin/env bash
# ============================================================
# Адаптери терміналів: kitty, ghostty, wezterm
# ============================================================

# kitty: рендерить окремий theme.conf і підключає його через marker-блок.
# Старі include тем коментуються, щоб не перекривали нову.
tm_apply_kitty() {
    local dir config theme_file slug begin end
    dir="${KITTY_CONFIG_DIRECTORY:-$TM_CONFIG_HOME/kitty}"
    config="$dir/kitty.conf"
    slug="themes-manager-$TM_THEME_SLUG"
    theme_file="$dir/themes/$slug.conf"
    begin="# >>> themes_manager >>>"
    end="# <<< themes_manager <<<"

    tm_render "$TM_ROOT/templates/kitty/theme.conf" "$theme_file" kitty || return 1

    if [ ! -f "$config" ]; then
        tm_write_file "$config" "" kitty || return 1
    fi

    if ! grep -qF "$begin" "$config" 2>/dev/null; then
        tm_comment_lines "$config" '^[[:space:]]*include[[:space:]]+themes/' "$begin" "$end" kitty
    fi

    tm_upsert_marker "$config" "$begin" "$end" "include themes/$slug.conf" kitty
}

# ghostty: аналогічно kitty, але підключає тему рядком theme = <slug>.
tm_apply_ghostty() {
    local dir config theme_file slug begin end
    dir="$TM_CONFIG_HOME/ghostty"
    config="$dir/config.ghostty"
    slug="themes-manager-$TM_THEME_SLUG"
    theme_file="$dir/themes/$slug"
    begin="# >>> themes_manager >>>"
    end="# <<< themes_manager <<<"

    tm_render "$TM_ROOT/templates/ghostty/theme" "$theme_file" ghostty || return 1

    if [ ! -f "$config" ]; then
        tm_write_file "$config" "" ghostty || return 1
    fi

    if ! grep -qF "$begin" "$config" 2>/dev/null; then
        tm_comment_lines "$config" '^[[:space:]]*theme[[:space:]]*=' "$begin" "$end" ghostty
    fi

    tm_upsert_marker "$config" "$begin" "$end" "theme = $slug" ghostty
}

# Одноразова міграція appearance.lua: вбудований блок appearance.colors
# замінюється на require("colors"), а захардкожені кольори tab bar —
# на посилання на згенеровану палітру. Повторний запуск безпечний.
tm_wezterm_refactor_appearance() {
    local file="$1" content

    grep -q 'require("colors")' "$file" 2>/dev/null && return 0

    content="$(awk '
        /^appearance\.colors = \{/ { print "appearance.colors = require(\"colors\")"; skip = 1; next }
        skip && /^\}/ { skip = 0; next }
        !skip { print }
    ' "$file")"

    content="${content/local bg, fg/local c = require(\"colors\").tab_bar
	local bg, fg}"
    content="${content/bg, fg = \"#88C0D0\", \"#2E3440\"/bg, fg = c.active_tab.bg_color, c.active_tab.fg_color}"
    content="${content/bg, fg = \"#434C5E\", \"#ECEFF4\"/bg, fg = c.inactive_tab_hover.bg_color, c.inactive_tab_hover.fg_color}"
    content="${content/bg, fg = \"#3B4252\", \"#D8DEE9\"/bg, fg = c.inactive_tab.bg_color, c.inactive_tab.fg_color}"

    tm_write_file "$file" "$content" wezterm
}

# wezterm: генерує colors.lua і за потреби мігрує appearance.lua.
tm_apply_wezterm() {
    local dir
    dir="$TM_CONFIG_HOME/wezterm"

    tm_render "$TM_ROOT/templates/wezterm/colors.lua" "$dir/colors.lua" wezterm || return 1

    if [ -f "$dir/appearance.lua" ]; then
        tm_wezterm_refactor_appearance "$dir/appearance.lua" || return 1
    fi
}

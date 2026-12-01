#!/usr/bin/env bash
# ============================================================
# Адаптери shell-інструментів: bat, eza, fzf, starship, zsh
# ============================================================

# bat: генерує .tmTheme, прописує --theme у config і перебудовує кеш.
tm_apply_bat() {
    local dir config theme_name theme_file
    dir="${BAT_CONFIG_DIR:-$TM_CONFIG_HOME/bat}"
    config="$dir/config"
    theme_name="themes-manager-$TM_THEME_SLUG"
    theme_file="$dir/themes/$theme_name.tmTheme"

    tm_render "$TM_ROOT/templates/bat/theme.tmTheme" "$theme_file" bat || return 1

    if [ ! -f "$config" ]; then
        tm_write_file "$config" "--theme=\"$theme_name\"" bat || return 1
    elif ! tm_replace_line "$config" '^--theme=' "--theme=\"$theme_name\"" bat; then
        local content
        content="$(cat -- "$config")"$'\n'"--theme=\"$theme_name\""
        tm_write_file "$config" "$content" bat || return 1
    fi

    if [ "$TM_DRY_RUN" = 0 ] && tm_have bat; then
        BAT_CONFIG_DIR="$dir" bat cache --build >/dev/null 2>&1 || \
            tm_warn "bat: не вдалося перебудувати кеш тем"
    fi
}

# eza: генерує theme.yml, який eza підхоплює автоматично.
tm_apply_eza() {
    local dir
    dir="${EZA_CONFIG_DIR:-$TM_CONFIG_HOME/eza}"
    tm_render "$TM_ROOT/templates/eza/theme.yml" "$dir/theme.yml" eza
}

# fzf: додає кольори в FZF_DEFAULT_OPTS через marker-блок у fzf.zsh.
# Існуючі кольори користувача не видаляються — нові дописуються.
tm_apply_fzf() {
    local dir config colors begin end
    dir="$TM_CONFIG_HOME/fzf"
    config="$dir/fzf.zsh"
    begin="# >>> themes_manager >>>"
    end="# <<< themes_manager <<<"

    [ -f "$config" ] || { tm_skip "fzf: немає $config"; return 0; }

    colors="--color=fg:@FG@,bg:@BG@,hl:@ACCENT@,fg+:@FG_BRIGHT@,bg+:@SURFACE@"
    colors="$colors,hl+:@ACCENT_ALT@,info:@YELLOW@,prompt:@GREEN@,pointer:@ACCENT@"
    colors="$colors,marker:@RED@,spinner:@YELLOW@,header:@MUTED@,border:@BORDER@"
    colors="$colors,label:@BLUE@,preview-bg:@BG_ALT@,preview-border:@BORDER@"
    colors="$colors,query:@FG@,disabled:@MUTED@,gutter:@BG@"
    colors="$(printf '%s' "$colors" | sed \
        -e "s|@FG@|$FG|g" -e "s|@BG@|$BG|g" -e "s|@ACCENT@|$ACCENT|g" \
        -e "s|@FG_BRIGHT@|$FG_BRIGHT|g" -e "s|@SURFACE@|$SURFACE|g" \
        -e "s|@ACCENT_ALT@|$ACCENT_ALT|g" -e "s|@YELLOW@|$YELLOW|g" \
        -e "s|@GREEN@|$GREEN|g" -e "s|@RED@|$RED|g" \
        -e "s|@MUTED@|$MUTED|g" -e "s|@BORDER@|$BORDER|g" \
        -e "s|@BLUE@|$BLUE|g" -e "s|@BG_ALT@|$BG_ALT|g")"

    local block
    block="if [ -z \"\${FZF_TM_APPLIED:-}\" ]; then
    export FZF_DEFAULT_OPTS=\"\${FZF_DEFAULT_OPTS:-} $colors\"
    FZF_TM_APPLIED=1
fi"

    tm_upsert_marker "$config" "$begin" "$end" "$block" fzf
}

# starship: замінює всі секції [palettes.*] на одну згенеровану
# палітру themes-manager і вмикає її через palette = "themes-manager".
tm_apply_starship() {
    local dir config palette_block content
    dir="$TM_CONFIG_HOME/starship"
    config="${STARSHIP_CONFIG:-$dir/starship.toml}"

    [ -f "$config" ] || { tm_skip "starship: немає $config"; return 0; }

    palette_block="$(tm_render_string "$TM_ROOT/templates/starship/palette.toml")" || return 1

    content="$(cat -- "$config")"
    if ! printf '%s\n' "$content" | grep -q '^palette[[:space:]]*='; then
        content="palette = \"themes-manager\""$'\n'"$content"
    fi

    content="$(printf '%s\n' "$content" | awk '
        /^# >>> themes_manager >>>/ { inmark = 1; next }
        inmark { if ($0 == "# <<< themes_manager <<<") inmark = 0; next }
        /^\[palettes\./ { skip = 1; next }
        skip && /^\[/ { skip = 0 }
        skip { next }
        /^palette[[:space:]]*=/ && !done { print "palette = \"themes-manager\""; done = 1; next }
        { print }
    ')"

    content="$content"$'\n\n'"# >>> themes_manager >>>"$'\n'"$palette_block"$'\n'"# <<< themes_manager <<<"
    tm_write_file "$config" "$content" starship
}

# zsh: генерує colors.zsh, підключає його в plugins.zsh,
# прибирає старі ZSH_NORDIC_* змінні та оновлює індикатори режимів.
tm_apply_zsh() {
    local dir colors_file plugins begin end content
    dir="$TM_CONFIG_HOME/zsh"
    colors_file="$dir/colors.zsh"
    plugins="$dir/plugins.zsh"
    begin="# >>> themes_manager >>>"
    end="# <<< themes_manager <<<"

    tm_render "$TM_ROOT/templates/zsh/colors.zsh" "$colors_file" zsh || return 1

    [ -f "$plugins" ] || { tm_skip "zsh: немає $plugins"; return 0; }

    if ! grep -qF "$begin" "$plugins" 2>/dev/null; then
        content="$(awk -v b="$begin" -v e="$end" '
            /^typeset -g ZSH_NORDIC_/ && !done {
                print b
                print "source \"$ZSH_CONFIG_DIR/colors.zsh\""
                print e
                done = 1
                next
            }
            /^typeset -g ZSH_NORDIC_/ { next }
            { print }
        ' "$plugins")"
        tm_write_file "$plugins" "$content" zsh || return 1
    fi

    tm_upsert_marker "$plugins" "$begin" "$end" 'source "$ZSH_CONFIG_DIR/colors.zsh"' zsh || return 1

    tm_replace_line "$plugins" '^[[:space:]]*MODE_INDICATOR_VIINS=' \
        '    MODE_INDICATOR_VIINS="%F{${ZSH_NORDIC_GREEN}}[INSERT]%f"' zsh
    tm_replace_line "$plugins" '^[[:space:]]*MODE_INDICATOR_VICMD=' \
        '    MODE_INDICATOR_VICMD="%F{${ZSH_NORDIC_PURPLE}}[NORMAL]%f"' zsh
    tm_replace_line "$plugins" '^[[:space:]]*MODE_INDICATOR_REPLACE=' \
        '    MODE_INDICATOR_REPLACE="%F{${ZSH_NORDIC_YELLOW}}[REPLACE]%f"' zsh
    tm_replace_line "$plugins" '^[[:space:]]*MODE_INDICATOR_SEARCH=' \
        '    MODE_INDICATOR_SEARCH="%F{${ZSH_NORDIC_CYAN}}[SEARCH]%f"' zsh
    tm_replace_line "$plugins" '^[[:space:]]*MODE_INDICATOR_VISUAL=' \
        '    MODE_INDICATOR_VISUAL="%F{${ZSH_NORDIC_MAGENTA}}[VISUAL]%f"' zsh
    tm_replace_line "$plugins" '^[[:space:]]*MODE_INDICATOR_VLINE=' \
        '    MODE_INDICATOR_VLINE="%F{${ZSH_NORDIC_MAGENTA}}[V-LINE]%f"' zsh
}

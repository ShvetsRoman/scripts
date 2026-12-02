#!/usr/bin/env bash
# ============================================================
# Адаптери shell-інструментів: bat, eza, fzf, starship, zsh
# ============================================================

# bat: генерує .tmTheme, прописує --theme у config і перебудовує кеш.
tm_apply_bat() {
    local dir config theme_name theme_file
    dir="$(tm_app_config_dir bat)"
    config="$(tm_app_config_file bat)"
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
    dir="$(tm_app_config_dir eza)"
    tm_render "$TM_ROOT/templates/eza/theme.yml" "$dir/theme.yml" eza
}

# fzf: додає кольори в FZF_DEFAULT_OPTS через marker-блок у fzf.zsh.
# Існуючі кольори користувача не видаляються — нові дописуються.
tm_apply_fzf() {
    local dir config colors begin end
    dir="$(tm_app_config_dir fzf)"
    config="$(tm_app_config_file fzf)"
    begin="# >>> themes_manager >>>"
    end="# <<< themes_manager <<<"

    [ -f "$config" ] || { tm_skip "fzf: немає $config"; return 0; }

    colors="$(tm_render_string "$TM_ROOT/templates/fzf/colors.txt")" || return 1

    local block
    block="if [ -z \"\${FZF_TM_APPLIED:-}\" ]; then
    export FZF_DEFAULT_OPTS=\"\${FZF_DEFAULT_OPTS:-} $colors\"
    FZF_TM_APPLIED=1
fi"

    tm_upsert_marker "$config" "$begin" "$end" "$block" fzf || return 1
}

# starship: замінює всі секції [palettes.*] на одну згенеровану
# палітру themes-manager і вмикає її через palette = "themes-manager".
tm_apply_starship() {
    local config palette_block content begin end
    config="$(tm_app_config_file starship)"
    begin="# >>> themes_manager >>>"
    end="# <<< themes_manager <<<"

    [ -f "$config" ] || { tm_skip "starship: немає $config"; return 0; }

    palette_block="$(tm_render_string "$TM_ROOT/templates/starship/palette.toml")" || return 1

    content="$(cat -- "$config")"

    # Наш блок завжди перегенеровується: прибираємо його разом з маркерами.
    # Якщо кінцевого маркера немає — відмовляємось працювати з файлом,
    # щоб не знищити вміст після початкового маркера.
    if tm_has_marker "$config" "$begin"; then
        content="$(printf '%s\n' "$content" | awk -v b="$begin" -v e="$end" '
            function trim(s) {
                sub(/^[ \t]+/, "", s)
                sub(/[ \t]+$/, "", s)
                return s
            }
            {
                line = trim($0)
                if (!inblk && !done && line == b) { inblk = 1; done = 1; next }
                if (inblk) {
                    if (line == e) { inblk = 0 }
                    next
                }
                print
            }
            END { if (inblk) exit 3 }
        ')" || {
            tm_err "starship: у $config немає кінцевого маркера «$end» — файл не змінено"
            return 1
        }
    fi

    # Прибираємо всі секції [palettes.*]: активна палітра завжди наша.
    content="$(printf '%s\n' "$content" | awk '
        /^[[:space:]]*\[palettes\./ { skip = 1; next }
        skip && /^[[:space:]]*\[/ { skip = 0 }
        skip { next }
        { print }
    ')"

    # Вмикаємо палітру рівно один раз.
    if printf '%s\n' "$content" | grep -qE '^[[:space:]]*palette[[:space:]]*='; then
        content="$(printf '%s\n' "$content" | awk '
            !done && /^[[:space:]]*palette[[:space:]]*=/ {
                print "palette = \"themes-manager\""
                done = 1
                next
            }
            { print }
        ')"
    else
        content="palette = \"themes-manager\""$'\n'"$content"
    fi

    if [ -n "$content" ]; then
        content="$content"$'\n\n'"$begin"$'\n'"$palette_block"$'\n'"$end"
    else
        content="$begin"$'\n'"$palette_block"$'\n'"$end"
    fi
    tm_write_file "$config" "$content" starship || return 1
}

# zsh: генерує colors.zsh, підключає його в plugins.zsh,
# прибирає старі ZSH_NORDIC_* змінні та оновлює індикатори режимів.
tm_apply_zsh() {
    local dir colors_file plugins begin end content source_line
    dir="$(tm_app_config_dir zsh)"
    colors_file="$dir/colors.zsh"
    plugins="$dir/plugins.zsh"
    begin="# >>> themes_manager >>>"
    end="# <<< themes_manager <<<"

    tm_render "$TM_ROOT/templates/zsh/colors.zsh" "$colors_file" zsh || return 1

    [ -f "$plugins" ] || { tm_skip "zsh: немає $plugins"; return 0; }

    # Прибираємо змінні з попередньої версії адаптера: тепер кольори
    # задає згенерований colors.zsh.
    content="$(awk '/^[[:space:]]*typeset -g ZSH_NORDIC_/ { next } { print }' "$plugins")"
    tm_write_file "$plugins" "$content" zsh || return 1

    # Абсолютний шлях, але з повагою до ZSH_CONFIG_DIR, якщо він є.
    source_line="source \"\${ZSH_CONFIG_DIR:-$dir}/colors.zsh\""
    tm_upsert_marker "$plugins" "$begin" "$end" "$source_line" zsh || return 1

    # Індикатори режимів оновлюються, лише якщо вони є в конфігу.
    local key val
    while IFS='|' read -r key val; do
        [ -n "$key" ] || continue
        if grep -qE "^[[:space:]]*${key}=" "$plugins"; then
            tm_replace_line "$plugins" "^[[:space:]]*${key}=" "$val" zsh || return 1
        fi
    done <<'EOF'
MODE_INDICATOR_VIINS|    MODE_INDICATOR_VIINS="%F{${ZSH_NORDIC_GREEN}}[INSERT]%f"
MODE_INDICATOR_VICMD|    MODE_INDICATOR_VICMD="%F{${ZSH_NORDIC_PURPLE}}[NORMAL]%f"
MODE_INDICATOR_REPLACE|    MODE_INDICATOR_REPLACE="%F{${ZSH_NORDIC_YELLOW}}[REPLACE]%f"
MODE_INDICATOR_SEARCH|    MODE_INDICATOR_SEARCH="%F{${ZSH_NORDIC_CYAN}}[SEARCH]%f"
MODE_INDICATOR_VISUAL|    MODE_INDICATOR_VISUAL="%F{${ZSH_NORDIC_MAGENTA}}[VISUAL]%f"
MODE_INDICATOR_VLINE|    MODE_INDICATOR_VLINE="%F{${ZSH_NORDIC_MAGENTA}}[V-LINE]%f"
EOF
}

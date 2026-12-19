#!/usr/bin/env bash
# ============================================================
# Адаптери shell-інструментів: bat, eza, fzf, starship, zsh
# ============================================================

# bat: генерує .tmTheme, прописує --theme у config і перебудовує кеш.
tm_apply_bat() {
    local dir config theme_name theme_file template
    # Каталог конфігу bat і файл config.
    dir="$(tm_app_config_dir bat)"
    config="$(tm_app_config_file bat)"
    theme_name="themes-manager-$TM_THEME_SLUG"
    # Згенерована тема bat і її шаблон.
    theme_file="$dir/themes/$theme_name.tmTheme"
    template="$TM_TEMPLATE_DIR/bat/theme.tmTheme"

    tm_render "$template" "$theme_file" bat || return 1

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
    local dir theme_file template
    # Каталог конфігу eza і цільовий theme.yml.
    dir="$(tm_app_config_dir eza)"
    theme_file="$dir/theme.yml"
    # Шаблон конфігу eza у каталозі templates.
    template="$TM_TEMPLATE_DIR/eza/theme.yml"

    tm_render "$template" "$theme_file" eza
}

# fzf: додає кольори в FZF_DEFAULT_OPTS через marker-блок у fzf.zsh.
# Існуючі кольори користувача не видаляються — нові дописуються.
tm_apply_fzf() {
    local dir config colors begin end template
    # Каталог конфігу fzf і файл fzf.zsh.
    dir="$(tm_app_config_dir fzf)"
    config="$(tm_app_config_file fzf)"
    begin="# >>> themes_manager >>>"
    end="# <<< themes_manager <<<"
    # Шаблон кольорів fzf.
    template="$TM_TEMPLATE_DIR/fzf/colors.txt"

    [ -f "$config" ] || { tm_skip "fzf: немає $config"; return 0; }

    colors="$(tm_render_string "$template")" || return 1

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
    local config palette_block content begin end template
    # Файл конфігу starship.
    config="$(tm_app_config_file starship)"
    begin="# >>> themes_manager >>>"
    end="# <<< themes_manager <<<"
    # Шаблон палітри starship.
    template="$TM_TEMPLATE_DIR/starship/palette.toml"

    [ -f "$config" ] || { tm_skip "starship: немає $config"; return 0; }

    palette_block="$(tm_render_string "$template")" || return 1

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

# Оновлює marker-блок із source colors.zsh у plugins.zsh.
# Блок ставиться після початкових коментарів/порожніх рядків (перед кодом),
# щоб ZSH_TM_* були визначені до MODE_INDICATOR_* і ZSH_AUTOSUGGEST_*.
# Старий блок прибирається з попередньої позиції; якщо кінцевого маркера
# немає — файл не змінюється і повертається помилка.
# Використання: tm_zsh_upsert_source <file> <begin> <end> <source-line>
tm_zsh_upsert_source() {
    local file="$1" begin="$2" end="$3" source_line="$4"
    local content

    content="$(awk -v b="$begin" -v e="$end" -v src="$source_line" '
        function trim(s) {
            sub(/^[ \t]+/, "", s)
            sub(/[ \t]+$/, "", s)
            return s
        }
        {
            raw[NR] = $0
            t = trim($0)
            if (!inblk && !has_blk && t == b) {
                inblk = 1
                has_blk = 1
                blk_start = NR
                next
            }
            if (inblk) {
                if (t == e) {
                    inblk = 0
                    blk_end = NR
                }
                next
            }
            # Перше використання змінних кольорів поза marker-блоком.
            if (first_use == 0 && $0 !~ /^[ \t]*#/ &&
                $0 ~ /(ZSH_TM_|MODE_INDICATOR_)/) {
                first_use = NR
            }
        }
        END {
            if (inblk) exit 3

            # Якщо блок уже стоїть до першого використання кольорів —
            # оновлюємо його на місці, щоб не змінювати структуру файлу.
            if (has_blk && (first_use == 0 || blk_start < first_use)) {
                for (i = 1; i <= NR; i++) {
                    if (i == blk_start) {
                        print b
                        print src
                        print e
                    }
                    if (i >= blk_start && i <= blk_end) continue
                    print raw[i]
                }
                exit 0
            }

            # Інакше прибираємо старий блок і ставимо новий після
            # початкових коментарів/порожніх рядків (перед кодом).
            n = 0
            for (i = 1; i <= NR; i++) {
                if (has_blk && i >= blk_start && i <= blk_end) continue
                lines[++n] = raw[i]
            }
            k = 0
            for (i = 1; i <= n; i++) {
                if (lines[i] ~ /^[ \t]*#/ || lines[i] ~ /^[ \t]*$/) k = i
                else break
            }
            for (i = 1; i <= n; i++) {
                if (i == k + 1) {
                    print b
                    print src
                    print e
                }
                print lines[i]
            }
            if (k == n) {
                if (n > 0) print ""
                print b
                print src
                print e
            }
        }
    ' "$file")" || {
        tm_err "$file: немає кінцевого маркера «$end» після «$begin» — файл не змінено"
        return 1
    }

    tm_write_file "$file" "$content" zsh
}

# zsh: генерує colors.zsh, підключає його в plugins.zsh,
# прибирає старі ZSH_NORDIC_* змінні та оновлює індикатори режимів.
tm_apply_zsh() {
    local dir colors_file plugins colors_name begin end content source_line template
    # Каталог конфігу zsh, згенерований файл кольорів і plugins.zsh.
    dir="$(tm_app_config_dir zsh)"
    colors_name="colors.zsh"
    colors_file="$dir/$colors_name"
    plugins="$dir/plugins.zsh"
    begin="# >>> themes_manager >>>"
    end="# <<< themes_manager <<<"
    # Шаблон кольорів zsh.
    template="$TM_TEMPLATE_DIR/zsh/colors.zsh"

    tm_render "$template" "$colors_file" zsh || return 1

    [ -f "$plugins" ] || { tm_skip "zsh: немає $plugins"; return 0; }

    # Прибираємо змінні з попередньої версії адаптера: тепер кольори
    # задає згенерований colors.zsh.
    content="$(awk '/^[[:space:]]*typeset -g ZSH_NORDIC_/ { next } { print }' "$plugins")"
    tm_write_file "$plugins" "$content" zsh || return 1

    # Шлях відносний до самого plugins.zsh (із повагою до ZSH_CONFIG_DIR),
    # щоб згенерований конфіг був переносимим між машинами.
    source_line="source \"\${ZSH_CONFIG_DIR:-\${0:A:h}}/$colors_name\""
    tm_zsh_upsert_source "$plugins" "$begin" "$end" "$source_line" || return 1

    # Індикатори режимів оновлюються, лише якщо вони є в конфігу.
    local key val
    while IFS='|' read -r key val; do
        [ -n "$key" ] || continue
        if grep -qE "^[[:space:]]*${key}=" "$plugins"; then
            tm_replace_line "$plugins" "^[[:space:]]*${key}=" "$val" zsh || return 1
        fi
    done <<'EOF'
MODE_INDICATOR_VIINS|    MODE_INDICATOR_VIINS="%F{${ZSH_TM_GREEN}}[INSERT]%f"
MODE_INDICATOR_VICMD|    MODE_INDICATOR_VICMD="%F{${ZSH_TM_PURPLE}}[NORMAL]%f"
MODE_INDICATOR_REPLACE|    MODE_INDICATOR_REPLACE="%F{${ZSH_TM_YELLOW}}[REPLACE]%f"
MODE_INDICATOR_SEARCH|    MODE_INDICATOR_SEARCH="%F{${ZSH_TM_CYAN}}[SEARCH]%f"
MODE_INDICATOR_VISUAL|    MODE_INDICATOR_VISUAL="%F{${ZSH_TM_MAGENTA}}[VISUAL]%f"
MODE_INDICATOR_VLINE|    MODE_INDICATOR_VLINE="%F{${ZSH_TM_MAGENTA}}[V-LINE]%f"
EOF
}

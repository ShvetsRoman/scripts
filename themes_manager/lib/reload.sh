#!/usr/bin/env bash
# ============================================================
# Перезавантаження конфігів (best-effort)
# ============================================================

# Best-effort перезавантаження після apply.
# Ніколи не вважається помилкою: якщо reload неможливий,
# друкується підказка, що зробити вручну.
# Вимкнути можна прапорцем --no-reload (TM_RELOAD=0).
tm_reload_app() {
    local app="$1"

    [ "$TM_RELOAD" = 1 ] || return 0

    # Кожен додаток має власний спосіб застосувати новий конфіг.
    # kitty/ghostty вміють перечитати файл на льоту, решта — ні.
    case "$app" in
        kitty)
            if pgrep -x kitty >/dev/null 2>&1; then
                if pkill -USR1 -x kitty >/dev/null 2>&1; then
                    tm_ok "kitty: конфіг перечитано (SIGUSR1)"
                else
                    tm_warn "kitty: не вдалося надіслати SIGUSR1"
                fi
            fi
            ;;
        ghostty)
            if command -v ghostty >/dev/null 2>&1 && ghostty +help 2>/dev/null | grep -q 'reload-config'; then
                ghostty +reload-config >/dev/null 2>&1 && tm_ok "ghostty: конфіг перечитано"
            else
                tm_info "ghostty: перезапустіть вікно або Ctrl+Shift+,"
            fi
            ;;
        wezterm)
            tm_info "wezterm: перечитує конфіг автоматично"
            ;;
        fzf | zsh | starship)
            tm_info "$app: зміни діятимуть у новому shell"
            ;;
        nvim | mc | yazi | superfile | luciole | opencode)
            tm_info "$app: потрібен перезапуск"
            ;;
        bat)
            tm_info "bat: нові виклики використають тему"
            ;;
        eza)
            tm_info "eza: нові виклики використають тему"
            ;;
    esac
}

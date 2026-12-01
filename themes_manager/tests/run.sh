#!/usr/bin/env bash
# ============================================================
# Самостійні перевірки themes_manager.
# Не торкаються справжніх конфігів: усе працює в тимчасовому HOME.
# ============================================================

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d /tmp/themes-manager-test.XXXXXX)"
PASS=0
FAIL=0
SKIP=0

cleanup() {
    rm -rf -- "$TMP"
}
trap cleanup EXIT

ok()   { PASS=$((PASS + 1)); printf '[PASS] %s\n' "$*"; }
bad()  { FAIL=$((FAIL + 1)); printf '[FAIL] %s\n' "$*"; }
skip() { SKIP=$((SKIP + 1)); printf '[SKIP] %s\n' "$*"; }

export HOME="$TMP/home"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_DATA_HOME="$HOME/.local/share"
export TM_BACKUP_ROOT="$TMP/backups"
export TM_CURRENT_FILE="$TMP/.current"
export EZA_CONFIG_DIR="$XDG_CONFIG_HOME/eza"
export STARSHIP_CONFIG="$XDG_CONFIG_HOME/starship/starship.toml"
export BAT_CONFIG_DIR="$XDG_CONFIG_HOME/bat"
export KITTY_CONFIG_DIRECTORY="$XDG_CONFIG_HOME/kitty"
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME"

# --- 1. Валідність вбудованих палітр -------------------------
for p in "$ROOT"/palettes/*.conf; do
    name="${p##*/}"
    name="${name%.conf}"
    if (
        . "$ROOT/lib/common.sh"
        . "$ROOT/lib/palette.sh"
        TM_THEME="$name" tm_palette_validate "$name" >/dev/null 2>&1
    ); then
        ok "палітра валідна: $name.conf"
    else
        bad "палітра невалідна: $name.conf"
    fi
done

# --- 2. Невалідна палітра відхиляється -----------------------
cat >"$TMP/broken.conf" <<'EOF'
THEME_LABEL="Broken"
THEME_SLUG="broken"
BG="not-a-color"
EOF
if (
    . "$ROOT/lib/common.sh"
    . "$ROOT/lib/palette.sh"
    TM_THEME=broken tm_palette_validate broken >/dev/null 2>&1
); then
    bad "невалідна палітра прийнята"
else
    ok "невалідна палітра відхилена"
fi

# --- 3. Рендер усіх шаблонів без незамінених змінних ---------
for theme in nord mcmojave-dark; do
    while IFS= read -r tpl; do
        out="$(
            . "$ROOT/lib/common.sh"
            . "$ROOT/lib/palette.sh"
            tm_palette_load "$theme" >/dev/null 2>&1
            tm_render_string "$tpl"
        )"
        if printf '%s' "$out" | grep -qE '@[A-Z][A-Z0-9_]*@'; then
            bad "незамінені змінні: ${tpl#"$ROOT"/} ($theme)"
        else
            ok "шаблон відрендерено: ${tpl#"$ROOT"/} ($theme)"
        fi
    done < <(find "$ROOT/templates" -type f | sort)
done

# --- 4. Bufferline: активний буфер має підкреслений індикатор -
nvim_colors="$(
    . "$ROOT/lib/common.sh"
    . "$ROOT/lib/palette.sh"
    tm_palette_load nord >/dev/null 2>&1
    tm_render_string "$ROOT/templates/nvim/colors.lua"
)"
if printf '%s\n' "$nvim_colors" |
    grep -A6 'set("BufferLineBufferSelected"' |
    grep -q 'underline = true' &&
   printf '%s\n' "$nvim_colors" |
    grep -A6 'set("BufferLineIndicatorSelected"' |
    grep -q 'underline = true' &&
   printf '%s\n' "$nvim_colors" |
    grep -q 'sp = p.accent'; then
    ok "Neovim Bufferline: активна вкладка та індикатор підкреслені"
else
    bad "Neovim Bufferline: відсутнє підкреслення активної вкладки або індикатора"
fi

# --- 5. Marker-блок ідемпотентний ----------------------------
(
    . "$ROOT/lib/common.sh"
    . "$ROOT/lib/palette.sh"
    TM_DRY_RUN=0
    TM_BACKUP_DIR="$TMP/bk4"
    TM_BACKUP_INDEX="$TMP/bk4/index"
    mkdir -p "$TM_BACKUP_DIR"
    f="$TMP/marker.txt"
    printf 'base\n' >"$f"
    tm_upsert_marker "$f" '# >>> themes_manager >>>' '# <<< themes_manager <<<' 'line one' test
    cp "$f" "$TMP/marker.1"
    tm_upsert_marker "$f" '# >>> themes_manager >>>' '# <<< themes_manager <<<' 'line one' test
    diff -q "$TMP/marker.1" "$f" >/dev/null
) && ok "marker-блок ідемпотентний" || bad "marker-блок не ідемпотентний"

# --- 6. Повний цикл kitty: apply -> apply -> restore ---------
KITTY="$XDG_CONFIG_HOME/kitty"
mkdir -p "$KITTY/themes"
cat >"$KITTY/kitty.conf" <<'EOF'
font_size 11
include themes/Day.conf
EOF
before_hash="$(sha256sum "$KITTY/kitty.conf" | cut -d' ' -f1)"

if "$ROOT/theme" apply nord --only kitty --no-reload >"$TMP/apply1.log" 2>&1; then
    ok "apply завершився успішно"
else
    bad "apply завершився з помилкою"
fi

if grep -qF '# >>> themes_manager >>>' "$KITTY/kitty.conf" &&
   grep -qF 'include themes/themes-manager-nord.conf' "$KITTY/kitty.conf" &&
   grep -qF '# include themes/Day.conf' "$KITTY/kitty.conf"; then
    ok "kitty.conf отримав marker-блок і закоментований старий include"
else
    bad "kitty.conf не отримав очікуваних змін"
fi

after_first="$(sha256sum "$KITTY/kitty.conf" | cut -d' ' -f1)"
if "$ROOT/theme" apply nord --only kitty --no-reload >"$TMP/apply2.log" 2>&1; then
    after_second="$(sha256sum "$KITTY/kitty.conf" | cut -d' ' -f1)"
    if [ "$after_first" = "$after_second" ]; then
        ok "повторний apply не змінює kitty.conf"
    else
        bad "повторний apply змінив kitty.conf"
    fi
else
    bad "повторний apply завершився з помилкою"
fi

ts=""
while IFS= read -r cand; do
    [ -n "$cand" ] || continue
    if [ -s "$cand/manifest.txt" ]; then
        ts="$cand"
        break
    fi
done < <(find "$TM_BACKUP_ROOT" -name manifest.txt -printf '%h\n' 2>/dev/null)
if [ -n "$ts" ] && [ -f "$ts/manifest.txt" ] && "$ROOT/theme" restore >"$TMP/restore.log" 2>&1; then
    restored_hash="$(sha256sum "$KITTY/kitty.conf" | cut -d' ' -f1)"
    if [ "$before_hash" = "$restored_hash" ]; then
        ok "restore повернув kitty.conf побайтово"
    else
        bad "restore не повернув kitty.conf побайтово"
    fi
else
    bad "restore завершився з помилкою"
fi

# --- 7. Відсутній додаток пропускається ----------------------
if "$ROOT/theme" apply nord --only eza --no-reload >"$TMP/skip.log" 2>&1; then
    ok "відсутній додаток не є помилкою"
else
    bad "відсутній додаток спричинив помилку"
fi

# --- 8. --only не змінює активну тему -----------------------
if [ ! -e "$TM_CURRENT_FILE" ]; then
    ok "--only не записує .current"
else
    bad "--only змінив .current"
fi

printf '\nPASS: %d, FAIL: %d, SKIP: %d\n' "$PASS" "$FAIL" "$SKIP"
[ "$FAIL" -eq 0 ]

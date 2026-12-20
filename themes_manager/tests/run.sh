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
    chmod -R u+rwX "$TMP" 2>/dev/null || true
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
export TM_BACKUP_KEEP=5
export EZA_CONFIG_DIR="$XDG_CONFIG_HOME/eza"
export STARSHIP_CONFIG="$XDG_CONFIG_HOME/starship/starship.toml"
export BAT_CONFIG_DIR="$XDG_CONFIG_HOME/bat"
export KITTY_CONFIG_DIRECTORY="$XDG_CONFIG_HOME/kitty"
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME"

# Записує файл разом із батьківськими каталогами.
put() {
    mkdir -p "$(dirname "$1")"
    printf '%s\n' "$2" >"$1"
}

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
mkdir -p "$TMP/palettes"
cat >"$TMP/palettes/broken.conf" <<'EOF'
THEME_LABEL="Broken"
THEME_SLUG="broken"
THEME_MODE="dark"
BG="not-a-color"
EOF
if (
    . "$ROOT/lib/common.sh"
    . "$ROOT/lib/palette.sh"
    TM_PALETTE_DIR="$TMP/palettes" tm_palette_validate broken >/dev/null 2>&1
); then
    bad "невалідна палітра прийнята"
else
    ok "невалідна палітра відхилена"
fi

# --- 3. Усі шаблони рендеряться без залишків @КЛЮЧ@ ----------
for tpl in $(find "$ROOT/templates" -type f | sort); do
    for theme in nord mcmojave-dark mcmojave-light; do
        rel="${tpl#"$ROOT"/}"
        if ! out="$(
            . "$ROOT/lib/common.sh"
            . "$ROOT/lib/palette.sh"
            tm_palette_load "$theme" >/dev/null 2>&1 || exit 1
            tm_render_string "$tpl" || exit 1
        )"; then
            bad "рендер не вдався: $rel ($theme)"
            continue
        fi
        if [ -z "$out" ]; then
            bad "порожній рендер: $rel ($theme)"
        elif printf '%s' "$out" | grep -qE '@[A-Z][A-Z0-9_]*@'; then
            bad "залишились плейсхолдери: $rel ($theme)"
        else
            ok "шаблон відрендерено: $rel ($theme)"
        fi
    done
done

# --- 3a. nvim: vim.o.background відповідає THEME_MODE -------
if (
    . "$ROOT/lib/common.sh"
    . "$ROOT/lib/palette.sh"
    for theme in nord mcmojave-dark mcmojave-light; do
        tm_palette_load "$theme" >/dev/null 2>&1 || exit 1
        out="$(tm_render_string "$ROOT/templates/nvim/colors.lua")" || exit 1
        grep -qxF "vim.o.background = \"$TM_THEME_MODE\"" <<<"$out" || exit 1
    done
); then
    ok "nvim: vim.o.background відповідає THEME_MODE"
else
    bad "nvim: vim.o.background не відповідає THEME_MODE"
fi

# --- 4. doctor запускається ----------------------------------
if "$ROOT/theme.sh" doctor >/dev/null 2>&1; then
    ok "doctor завершився успішно"
else
    bad "doctor завершився з помилкою"
fi

# --- Підготовка конфігів для повного apply -------------------
put "$XDG_CONFIG_HOME/kitty/kitty.conf" 'font_size 12
include themes/old.conf'
put "$XDG_CONFIG_HOME/ghostty/config.ghostty" 'theme = old-theme'
put "$XDG_CONFIG_HOME/starship/starship.toml" 'format = "$all"
palette = "other"

[palettes.other]
x = "#000000"

[character]
success_symbol = ">"'
put "$XDG_CONFIG_HOME/zsh/.zshrc" 'source "$HOME/.config/zsh/plugins.zsh"'
put "$XDG_CONFIG_HOME/zsh/plugins.zsh" "typeset -g ZSH_NORDIC_RED='#bf616a'
    MODE_INDICATOR_VIINS=\"[I]\""
put "$XDG_CONFIG_HOME/yazi/theme.toml" '[manager]
ratio = [1, 2]

[mgr]
dark = "should-stay"

[flavor]
dark = "old"'
put "$XDG_CONFIG_HOME/superfile/config.toml" 'theme = "old"'
put "$BAT_CONFIG_DIR/config" '--theme="old"'
put "$EZA_CONFIG_DIR/theme.yml" 'theme: old'
put "$XDG_CONFIG_HOME/fzf/fzf.zsh" '# fzf'
put "$XDG_CONFIG_HOME/nvim/init.lua" 'require("config.palette")'
put "$XDG_CONFIG_HOME/nvim/lua/plugins/ui/lualine.lua" 'local colors = {
  fg = "#D8DEE9",
  bg = "#3B4252",
}
local keep_me = true'
put "$XDG_CONFIG_HOME/nvim/lua/plugins/ui/bufferline.lua" 'local colors = {
  accent = "#88C0D0",
}
local keep_bufferline = true'
put "$XDG_CONFIG_HOME/nvim/lua/config/highlights.lua" 'local palette = {
  fg = "#ffffff",
}'
cp -- "$XDG_CONFIG_HOME/nvim/lua/plugins/ui/lualine.lua" "$TMP/nvim-lualine.orig"
cp -- "$XDG_CONFIG_HOME/nvim/lua/plugins/ui/bufferline.lua" "$TMP/nvim-bufferline.orig"
cp -- "$XDG_CONFIG_HOME/nvim/lua/config/highlights.lua" "$TMP/nvim-highlights.orig"
put "$XDG_CONFIG_HOME/mc/ini" '[Midnight-Commander]
skin=old'
put "$XDG_CONFIG_HOME/luciole/colors.toml" '# luciole'
put "$XDG_CONFIG_HOME/wezterm/wezterm.lua" 'return {}'

cp -- "$XDG_CONFIG_HOME/kitty/kitty.conf" "$TMP/kitty.orig"
kitty_hash() { sha256sum "$XDG_CONFIG_HOME/kitty/kitty.conf" | awk '{print $1}'; }
KITTY_ORIG_HASH="$(kitty_hash)"

# --- 5. Повний apply -----------------------------------------
if "$ROOT/theme.sh" apply nord --no-reload >"$TMP/apply.log" 2>&1; then
    ok "apply nord завершився успішно"
else
    bad "apply nord завершився з помилкою"
    sed -n '1,40p' "$TMP/apply.log"
fi

# --- 6. Активна тема записана --------------------------------
if [ "$(cat -- "$TM_CURRENT_FILE" 2>/dev/null)" = "nord" ]; then
    ok ".current містить nord"
else
    bad ".current не оновлено"
fi

# --- 7. kitty: блок і коментар старого include ---------------
if grep -qF '# >>> themes_manager >>>' "$XDG_CONFIG_HOME/kitty/kitty.conf" &&
    grep -qF 'include themes/themes-manager-nord.conf' "$XDG_CONFIG_HOME/kitty/kitty.conf" &&
    grep -qF '# include themes/old.conf' "$XDG_CONFIG_HOME/kitty/kitty.conf"; then
    ok "kitty: старий include закоментовано, новий додано"
else
    bad "kitty: очікуваний блок не знайдено"
fi

# --- 8. ghostty: theme у marker-блоці ------------------------
if grep -qF '# theme = old-theme' "$XDG_CONFIG_HOME/ghostty/config.ghostty" &&
    grep -qF 'theme = themes-manager-nord' "$XDG_CONFIG_HOME/ghostty/config.ghostty"; then
    ok "ghostty: theme оновлено"
else
    bad "ghostty: theme не оновлено"
fi

# --- 9. nvim: палітра генерується, рукописні файли не змінюються ---
if cmp -s "$XDG_CONFIG_HOME/nvim/lua/plugins/ui/lualine.lua" "$TMP/nvim-lualine.orig" &&
    cmp -s "$XDG_CONFIG_HOME/nvim/lua/plugins/ui/bufferline.lua" "$TMP/nvim-bufferline.orig" &&
    cmp -s "$XDG_CONFIG_HOME/nvim/lua/config/highlights.lua" "$TMP/nvim-highlights.orig"; then
    ok "nvim: рукописні файли не змінено"
else
    bad "nvim: генератор змінив рукописні файли"
fi

if grep -qF 'Тема: Nord' "$XDG_CONFIG_HOME/nvim/lua/config/palette.lua" &&
    grep -qF 'vim.g.colors_name = "themes-manager-nord"' \
        "$XDG_CONFIG_HOME/nvim/colors/themes-manager-nord.lua"; then
    ok "nvim: palette.lua і colors/themes-manager-nord.lua згенеровано"
else
    bad "nvim: згенеровані файли палітри відсутні або некоректні"
fi

if grep -qF -- '-- >>> themes_manager >>>' "$XDG_CONFIG_HOME/nvim/init.lua" &&
    grep -qF 'vim.cmd.colorscheme("themes-manager-nord")' "$XDG_CONFIG_HOME/nvim/init.lua"; then
    ok "nvim: тему підключено в init.lua"
else
    bad "nvim: блок теми в init.lua відсутній"
fi

if [ ! -e "$XDG_CONFIG_HOME/nvim/lua/plugins/colorscheme.lua" ]; then
    ok "nvim: застарілий plugins/colorscheme.lua не створюється"
else
    bad "nvim: створено застарілий plugins/colorscheme.lua"
fi

# --- 10. yazi: dark лише в [flavor] --------------------------
yazi="$XDG_CONFIG_HOME/yazi/theme.toml"
if grep -qF 'dark = "should-stay"' "$yazi" &&
    grep -qF 'dark = "themes-manager-nord"' "$yazi"; then
    ok "yazi: dark змінено саме в [flavor]"
else
    bad "yazi: змінено не той dark"
fi

# --- 11. starship: одна палітра і блок -----------------------
star="$XDG_CONFIG_HOME/starship/starship.toml"
if [ "$(grep -c '^palette = "themes-manager"' "$star")" -eq 1 ] &&
    ! grep -qF '[palettes.other]' "$star" &&
    grep -qF '[palettes.themes-manager]' "$star" &&
    grep -qF '[character]' "$star"; then
    ok "starship: палітра замінена, решта конфігу збережена"
else
    bad "starship: палітра замінена некоректно"
fi

# --- 12. zsh: source colors.zsh до індикаторів і без ZSH_NORDIC_* ---
zsh="$XDG_CONFIG_HOME/zsh/plugins.zsh"
zsh_source_line="$(grep -nF '/colors.zsh"' "$zsh" | head -n 1 | cut -d: -f1)"
zsh_indicator_line="$(grep -nF 'MODE_INDICATOR_VIINS=' "$zsh" | head -n 1 | cut -d: -f1)"
if [ -n "$zsh_source_line" ] && [ -n "$zsh_indicator_line" ] &&
    [ "$zsh_source_line" -lt "$zsh_indicator_line" ] &&
    grep -qF 'source "${ZSH_CONFIG_DIR:-${0:A:h}}/colors.zsh"' "$zsh" &&
    ! grep -qE 'source "[^"]*(/home/|/Users/|/root/|/tmp/)' "$zsh" &&
    ! grep -qF 'typeset -g ZSH_NORDIC_' "$zsh" &&
    grep -qF '[INSERT]' "$zsh"; then
    ok "zsh: source colors.zsh до індикаторів і без абсолютного шляху"
else
    bad "zsh: джерело кольорів або порядок індикаторів некоректні"
fi

# --- 12a. zsh: ZSH_TM_* як ANSI-індекси для живої палітри ----
zsh_colors="$XDG_CONFIG_HOME/zsh/colors.zsh"
if [ -f "$zsh_colors" ] &&
    [ "$(grep -cE "^typeset -g ZSH_TM_[A-Z_]+='([0-9]|1[0-5])'$" "$zsh_colors")" -eq 12 ] &&
    ! grep -qE "^typeset -g ZSH_TM_[A-Z_]+='#" "$zsh_colors" &&
    grep -qF "typeset -g ZSH_TM_GREEN='2'" "$zsh_colors" &&
    grep -qF "typeset -g ZSH_TM_GRAY='8'" "$zsh_colors"; then
    ok "zsh: ZSH_TM_* задано ANSI-індексами (оновлюються разом із палітрою термінала)"
else
    bad "zsh: colors.zsh містить hex або неочікувані значення ZSH_TM_*"
fi

# --- 13. opencode прибрано зі списку додатків ----------------
if (
    . "$ROOT/lib/common.sh"
    . "$ROOT/lib/palette.sh"
    . "$ROOT/lib/detect.sh"
    ! tm_is_known_app opencode
); then
    ok "opencode: інтеграцію теми прибрано"
else
    bad "opencode: досі відомий додаток"
fi

# --- 14. Повторний apply не змінює файли ---------------------
hash1="$(kitty_hash)"
if "$ROOT/theme.sh" apply nord --no-reload >/dev/null 2>&1 &&
    [ "$hash1" = "$(kitty_hash)" ]; then
    ok "повторний apply ідемпотентний"
else
    bad "повторний apply змінив kitty.conf"
fi

# --- 15. Бекап містить manifest ------------------------------
first_backup="$(find "$TM_BACKUP_ROOT" -name manifest.txt -printf '%h\n' 2>/dev/null | sort | head -n 1)"
if [ -n "$first_backup" ] && [ -s "$first_backup/manifest.txt" ]; then
    ok "бекап створено з непорожнім manifest"
else
    bad "бекап не створено"
fi

# --- 16. restore відновлює файл побайтово --------------------
if "$ROOT/theme.sh" restore --backup "${first_backup##*/}" >/dev/null 2>&1 &&
    [ "$(kitty_hash)" = "$KITTY_ORIG_HASH" ]; then
    ok "restore відновив kitty.conf побайтово"
else
    bad "restore не відновив kitty.conf"
fi

# --- 17. restore --dry-run нічого не змінює ------------------
printf 'SENTINEL\n' >"$XDG_CONFIG_HOME/kitty/kitty.conf"
"$ROOT/theme.sh" restore --dry-run --backup "${first_backup##*/}" >/dev/null 2>&1
if grep -qF 'SENTINEL' "$XDG_CONFIG_HOME/kitty/kitty.conf"; then
    ok "restore --dry-run не змінює файли"
else
    bad "restore --dry-run змінив файл"
fi
"$ROOT/theme.sh" restore --backup "${first_backup##*/}" >/dev/null 2>&1
if [ "$(kitty_hash)" = "$KITTY_ORIG_HASH" ]; then
    ok "повторний restore працює"
else
    bad "повторний restore не відновив файл"
fi

# --- 19. Пропуск відсутнього додатка -------------------------
mkdir -p "$TMP/emptyhome"
if env -u EZA_CONFIG_DIR \
    HOME="$TMP/emptyhome" XDG_CONFIG_HOME="$TMP/emptyhome/.config" \
    XDG_DATA_HOME="$TMP/emptyhome/.local/share" \
    TM_CURRENT_FILE="$TMP/empty.current" TM_BACKUP_ROOT="$TMP/empty-backups" \
    "$ROOT/theme.sh" apply nord --only eza --no-reload 2>&1 | grep -q 'SKIP'; then
    ok "відсутній додаток пропущено"
else
    bad "відсутній додаток не пропущено"
fi

# --- 20. --only не змінює .current ---------------------------
"$ROOT/theme.sh" apply mcmojave-dark --only eza --no-reload >/dev/null 2>&1
if [ "$(cat -- "$TM_CURRENT_FILE" 2>/dev/null)" = "nord" ]; then
    ok "--only не перезаписує .current"
else
    bad "--only перезаписав .current"
fi

# --- 21. restore без бекапів повертає помилку ----------------
mkdir -p "$TMP/empty-backups"
if TM_BACKUP_ROOT="$TMP/empty-backups" "$ROOT/theme.sh" restore >/dev/null 2>&1; then
    bad "restore без бекапів повернув 0"
else
    ok "restore без бекапів повертає помилку"
fi

# --- 22. Некоректний --backup відхиляється -------------------
if "$ROOT/theme.sh" restore --backup '../../etc' >/dev/null 2>&1; then
    bad "restore прийняв шлях поза бекапами"
else
    ok "restore відхиляє некоректний --backup"
fi

# --- 23. Некоректний slug палітри ----------------------------
if "$ROOT/theme.sh" apply '../nord' >/dev/null 2>&1; then
    bad "apply прийняв некоректний slug"
else
    ok "apply відхиляє некоректний slug"
fi

# --- 24. theme new у тимчасовому каталозі --------------------
mkdir -p "$TMP/palettes"
cp -- "$ROOT/palettes/nord.conf" "$TMP/palettes/nord.conf"
if TM_PALETTE_DIR="$TMP/palettes" "$ROOT/theme.sh" new mytheme --from nord >/dev/null 2>&1 &&
    grep -qF 'THEME_SLUG="mytheme"' "$TMP/palettes/mytheme.conf"; then
    ok "theme new створює похідну палітру"
else
    bad "theme new не створив палітру"
fi
if TM_PALETTE_DIR="$TMP/palettes" "$ROOT/theme.sh" new '../evil' --from nord >/dev/null 2>&1; then
    bad "theme new прийняв некоректну назву"
else
    ok "theme new відхиляє некоректну назву"
fi

# --- 25. Збій бекапу не перезаписує файл ---------------------
RO="$TMP/ro-backups"
mkdir -p "$RO"
chmod 0555 "$RO"
printf 'DO-NOT-TOUCH\n' >"$XDG_CONFIG_HOME/kitty/kitty.conf"
sentinel_hash="$(kitty_hash)"
if TM_BACKUP_ROOT="$RO" "$ROOT/theme.sh" apply nord --only kitty --no-reload >/dev/null 2>&1; then
    bad "apply без бекапу повернув 0"
else
    ok "apply без бекапу повертає помилку"
fi
if [ "$(kitty_hash)" = "$sentinel_hash" ]; then
    ok "без бекапу файл не перезаписано"
else
    bad "файл перезаписано без бекапу"
fi

# --- 25а. --no-backup записує без бекапу ----------------------
if TM_BACKUP_ROOT="$RO" "$ROOT/theme.sh" apply mcmojave-dark --only kitty --no-reload --no-backup >/dev/null 2>&1 &&
    grep -qF 'themes-manager-mcmojave-dark' "$XDG_CONFIG_HOME/kitty/kitty.conf"; then
    ok "--no-backup застосовує тему без бекапу"
else
    bad "--no-backup не застосував тему"
fi
if [ -z "$(find "$RO" -mindepth 1 -print -quit)" ]; then
    ok "--no-backup не створює каталог бекапу"
else
    bad "--no-backup створив бекап"
fi
chmod 0755 "$RO"

# --- 26. apply відмовляється від незакритого маркера ---------
put "$XDG_CONFIG_HOME/kitty/kitty.conf" 'font_size 12
# >>> themes_manager >>>
include themes/stale.conf
tail-line'
before_hash="$(kitty_hash)"
if "$ROOT/theme.sh" apply nord --only kitty --no-reload >/dev/null 2>&1; then
    bad "apply прийняв незакритий маркер"
else
    ok "apply відмовляється від незакритого маркера"
fi
if [ "$(kitty_hash)" = "$before_hash" ] &&
    grep -qF 'tail-line' "$XDG_CONFIG_HOME/kitty/kitty.conf"; then
    ok "файл без кінцевого маркера не змінений"
else
    bad "файл без кінцевого маркера зіпсовано"
fi

# --- 27. Юніт-тести marker-блоків ----------------------------
marker_test() {
    local file="$1" expect="$2" desc="$3"
    if (
        . "$ROOT/lib/common.sh"
        TM_DRY_RUN=0 TM_BACKUP_DIR="" TM_CHANGED_APPS=()
        tm_upsert_marker "$file" '# >>> themes_manager >>>' '# <<< themes_manager <<<' 'new line' test 2>/dev/null
    ); then
        if [ "$expect" = "ok" ]; then
            ok "$desc"
        else
            bad "$desc (очікувалася помилка)"
        fi
    else
        if [ "$expect" = "fail" ]; then
            ok "$desc"
        else
            bad "$desc (неочікувана помилка)"
        fi
    fi
}

put "$TMP/marker-no-end.conf" '# >>> themes_manager >>>
old line'
if marker_test "$TMP/marker-no-end.conf" fail "маркер без кінця відхилено" &&
    grep -qF 'old line' "$TMP/marker-no-end.conf"; then
    ok "маркер без кінця: вміст збережено"
else
    bad "маркер без кінця: вміст втрачено"
fi

put "$TMP/marker-spaces.conf" '# >>> themes_manager >>>   
old line
# <<< themes_manager <<<
tail line'
marker_test "$TMP/marker-spaces.conf" ok "маркер із пробілами оновлено"
if grep -qF 'new line' "$TMP/marker-spaces.conf" &&
    ! grep -qF 'old line' "$TMP/marker-spaces.conf" &&
    grep -qF 'tail line' "$TMP/marker-spaces.conf"; then
    ok "маркер із пробілами: блок замінено, хвіст збережено"
else
    bad "маркер із пробілами: некоректна заміна"
fi

# --- 28. Юніт-тести Lua-таблиць ------------------------------
put "$TMP/lua-ok.lua" 'local colors = {
  fg = "#fff",
  nested = { a = 1 },
}
local keep = true'
if (
    . "$ROOT/lib/common.sh"
    TM_DRY_RUN=0 TM_BACKUP_DIR="" TM_CHANGED_APPS=()
    tm_lua_replace_assignment "$TMP/lua-ok.lua" '^local colors = [{]' 'local colors = require("config.palette")' test 2>/dev/null
) && grep -qF 'local colors = require("config.palette")' "$TMP/lua-ok.lua" &&
    grep -qF 'local keep = true' "$TMP/lua-ok.lua"; then
    ok "Lua-таблиця з вкладеними дужками замінена"
else
    bad "Lua-таблиця замінена некоректно"
fi

put "$TMP/lua-broken.lua" 'local colors = {
  fg = "#fff",'
cp -- "$TMP/lua-broken.lua" "$TMP/lua-broken.orig"
if (
    . "$ROOT/lib/common.sh"
    TM_DRY_RUN=0 TM_BACKUP_DIR="" TM_CHANGED_APPS=()
    tm_lua_replace_assignment "$TMP/lua-broken.lua" '^local colors = [{]' 'local colors = require("config.palette")' test 2>/dev/null
); then
    bad "Lua без закриття прийнято"
elif cmp -s "$TMP/lua-broken.lua" "$TMP/lua-broken.orig"; then
    ok "Lua без закриття: файл не змінений"
else
    bad "Lua без закриття: файл зіпсовано"
fi

# --- 29. tm_toml_set не чіпає однойменний ключ поза секцією --
put "$TMP/toml.conf" '[other]
key = "stay"

[target]
key = "old"'
if (
    . "$ROOT/lib/common.sh"
    TM_DRY_RUN=0 TM_BACKUP_DIR="" TM_CHANGED_APPS=()
    tm_toml_set "$TMP/toml.conf" target '^[[:space:]]*key[[:space:]]*=' 'key = "new"' test
) && grep -qF 'key = "stay"' "$TMP/toml.conf" &&
    grep -qF 'key = "new"' "$TMP/toml.conf"; then
    ok "tm_toml_set змінює ключ лише у своїй секції"
else
    bad "tm_toml_set змінив не той ключ"
fi

# --- 30. zsh із власним ZSH_CONFIG_DIR і старим блоком унизу ----
custom_zsh="$TMP/custom-zsh"
put "$custom_zsh/.zshrc" 'source "$ZSH_CONFIG_DIR/plugins.zsh"'
put "$custom_zsh/plugins.zsh" "    MODE_INDICATOR_VIINS=\"[I]\"
# >>> themes_manager >>>
source \"old/colors.zsh\"
# <<< themes_manager <<<"
ZSH_CONFIG_DIR="$custom_zsh" "$ROOT/theme.sh" apply nord --only zsh \
    --no-reload --no-backup >/dev/null 2>&1
custom_source_line="$(grep -nF '/colors.zsh"' "$custom_zsh/plugins.zsh" 2>/dev/null | head -n 1 | cut -d: -f1)"
custom_indicator_line="$(grep -nF 'MODE_INDICATOR_VIINS=' "$custom_zsh/plugins.zsh" 2>/dev/null | head -n 1 | cut -d: -f1)"
if [ -f "$custom_zsh/colors.zsh" ] &&
    [ -n "$custom_source_line" ] && [ -n "$custom_indicator_line" ] &&
    [ "$custom_source_line" -lt "$custom_indicator_line" ] &&
    grep -qF 'source "${ZSH_CONFIG_DIR:-${0:A:h}}/colors.zsh"' "$custom_zsh/plugins.zsh" &&
    ! grep -qF "$custom_zsh" "$custom_zsh/plugins.zsh"; then
    ok "zsh: ZSH_CONFIG_DIR враховано, блок перенесено, шлях відносний"
else
    bad "zsh: ZSH_CONFIG_DIR, перенесення блоку або відносний шлях не працює"
fi

# --- Підсумок ------------------------------------------------
printf '\nPASS: %d, FAIL: %d, SKIP: %d\n' "$PASS" "$FAIL" "$SKIP"
[ "$FAIL" -eq 0 ]

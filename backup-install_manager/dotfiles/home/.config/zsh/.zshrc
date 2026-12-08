# ============================================================
# ZSHRC — ІНТЕРАКТИВНА СЕСІЯ ZSH (Arch Linux)
# ============================================================
# Порядок завантаження зверху вниз:
#   1 PATH → 2 опції → 3 історія → 4 доповнення → 5 аліаси →
#   6 клавіатура → 7 інтеграції → 8 ZLE-плагіни → 9 власні команди
#
# Змінні середовища (LANG, EDITOR, XDG) — у .zshenv, не тут.
# Аліаси — alias.zsh, ZLE-плагіни — plugins.zsh, свої команди — scripts/.

[[ -o interactive ]] || return 0

# --- Шляхи конфігурації, кешу та стану -------------------------
typeset -g ZSH_CONFIG_DIR="${ZDOTDIR:-$HOME/.config/zsh}"
typeset -g ZSH_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
typeset -g ZSH_STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/zsh"
if ! mkdir -p -- "$ZSH_CACHE_DIR" "$ZSH_STATE_DIR"; then
    print -u2 "zsh: не вдалося створити $ZSH_CACHE_DIR або $ZSH_STATE_DIR"
    return 1
fi

# ============================================================
# 1. PATH
# ============================================================

# Користувацькі програми мають пріоритет над системними.
if [[ -d "$HOME/.local/bin" ]]; then
    path=(
        "$HOME/.local/bin"
        $path
    )
fi
# Видалити дублікати з PATH.
typeset -U path PATH

# ============================================================
# 2. ОПЦІЇ
# ============================================================

setopt INTERACTIVE_COMMENTS AUTO_CD AUTO_LIST AUTO_MENU COMPLETE_IN_WORD
setopt AUTO_PUSHD PUSHD_IGNORE_DUPS EXTENDED_GLOB
unsetopt BEEP CORRECT

# ============================================================
# 3. ІСТОРІЯ
# ============================================================

HISTFILE="$ZSH_STATE_DIR/history"
HISTSIZE=50000
SAVEHIST=50000
setopt EXTENDED_HISTORY INC_APPEND_HISTORY HIST_FCNTL_LOCK
setopt HIST_IGNORE_DUPS HIST_EXPIRE_DUPS_FIRST HIST_IGNORE_SPACE
setopt HIST_REDUCE_BLANKS HIST_VERIFY HIST_NO_STORE
# Не змішуємо історію різних вікон.
unsetopt SHARE_HISTORY

# ============================================================
# 4. ДОПОВНЕННЯ
# ============================================================

# Системні функції доповнення Arch Linux (пакет zsh-completions).
# Каталог ставимо першим у fpath, щоб його доповнення мали пріоритет
fpath=(/usr/share/zsh/site-functions ${fpath:#/usr/share/zsh/site-functions})

# Модуль для меню вибору й кольорів у списку (menu select, list-colors)
zmodload zsh/complist

# compinit сам оновлює дамп, коли змінюється набір доповнень:
# нові команди після pacman -S підхоплюються автоматично.
# Дамп у $ZSH_CACHE_DIR прискорює старт оболонки
autoload -Uz compinit
compinit -d "$ZSH_CACHE_DIR/zcompdump"

# Кеш самих доповнень (швидше для apt/pacman/git тощо)
zstyle ':completion:*' use-cache yes
zstyle ':completion:*' cache-path "$ZSH_CACHE_DIR/zcompcache"

# Показувати приховані файли (.config, .zshenv) лише в автодоповненні.
# Не використовуйте `setopt GLOBDOTS`: воно діє на весь shell,
# і `rm *` зачепило б приховані файли теж
_comp_options+=(globdots)

# Інтерактивне меню: Tab і стрілки рухають по списку, Enter підтверджує
zstyle ':completion:*' menu select

# Shift+Tab: рух назад по меню
bindkey -M menuselect '^[[Z' reverse-menu-complete

# Правила пробуються по черзі, доки одне не дасть результат:
#   1) 'm:{a-zA-Z}={A-Za-z}' — не розрізняти великі й малі літери
#   2) 'r:|[._-]=** r:|=**'  — часткове доповнення: після . _ -
#                              або з будь-якого місця (dw → download.txt)
zstyle ':completion:*' matcher-list \
    'm:{a-zA-Z}={A-Za-z}' \
    'r:|[._-]=** r:|=**'

# Розкладати результати за групами (каталоги, файли, опції тощо).
# Без цього каталоги і файли потрапляють в один спільний список
zstyle ':completion:*' group-name ''

# Заголовок кожної групи, наприклад: -- directory --
# Щоб блоки йшли без заголовків, закоментуйте цей рядок
zstyle ':completion:*:descriptions' format '%F{cyan}-- %d --%f'

# Інформаційні повідомлення (жовтим)
zstyle ':completion:*:messages' format '%F{yellow}%d%f'

# Коли нічого не знайдено (червоним)
zstyle ':completion:*:warnings' format '%F{red}Немає відповідників: %d%f'

# Показувати пояснення біля варіантів, де вони є (опції команд)
zstyle ':completion:*' verbose yes

# Кольори файлів як у ls: беруться зі змінної LS_COLORS
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}

# Спершу блок каталогів, нижче блок файлів
zstyle ':completion:*' list-dirs-first true

# Усередині кожного блоку сортувати за назвою
zstyle ':completion:*' file-sort name

# Показувати `..` (батьківський каталог), але не `.`
zstyle ':completion:*' special-dirs ..

# Опції команд (--help, -v) лишати в порядку з довідки, не за алфавітом
zstyle ':completion:complete:*:options' sort false

# Порядок усередині блоку: крапка, цифри, літери, без урахування регістру.
# +x означає «не експортувати»: змінна діє лише в цій оболонці
# і не змінює поведінку ls, sort та інших програм.
# Локаль має бути згенерована: locale -a | grep en_US
typeset +x LC_COLLATE=en_US.UTF-8

# kill <Tab>: список процесів із кольорами
zstyle ':completion:*:*:kill:*:processes' list-colors '=(#b) #([0-9]#)*=0=01;31'
zstyle ':completion:*:*:kill:*' menu yes select

# Не пропонувати файли, які вже вказані в команді (cp a b <Tab>)
zstyle ':completion:*:(cp|mv|rm|diff):*' ignore-line other

# ============================================================
# 5. АЛІАСИ
# ============================================================

if [[ -r "$ZSH_CONFIG_DIR/alias.zsh" ]]; then
    source "$ZSH_CONFIG_DIR/alias.zsh"
else
    print -u2 "zsh: не знайдено $ZSH_CONFIG_DIR/alias.zsh"
fi

# ============================================================
# 6. КЛАВІАТУРА (EMACS-РЕЖИМ)
# ============================================================

bindkey -e

# Навігація історією за введеним префіксом.
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
# Дві послідовності: DECCKM (kitty, smkx) та звичайний режим.
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search
bindkey '^[OA' up-line-or-beginning-search
bindkey '^[OB' down-line-or-beginning-search

# Esc Esc: додати або зняти sudo з командного рядка.
sudo-command-line() {
    [[ -z "$BUFFER" ]] && zle up-history
    if [[ "$BUFFER" == sudo\ * ]]; then
        BUFFER="${BUFFER#sudo }"
    else
        BUFFER="sudo $BUFFER"
    fi
    CURSOR=${#BUFFER}
}
zle -N sudo-command-line
bindkey -M emacs '\e\e' sudo-command-line

# ============================================================
# 7. ІНТЕГРАЦІЇ (fzf / zoxide / starship)
# Завантажуємо лише за наявності програми.
# ============================================================

# Neovim completion
if (($+commands[nvim])); then
    autoload -Uz _vim
    compdef _vim nvim
fi

if (($+commands[fzf])); then
    eval "$(fzf --zsh)"
    if [[ -r "${XDG_CONFIG_HOME:-$HOME/.config}/fzf/fzf.zsh" ]]; then
        source "${XDG_CONFIG_HOME:-$HOME/.config}/fzf/fzf.zsh"
    fi
fi

if (($+commands[zoxide])); then
    eval "$(zoxide init zsh)"
fi

if (($+commands[starship])); then
    # Читається бінарником starship під час рендерингу промпта.
    export STARSHIP_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/starship/starship.toml"
    eval "$(starship init zsh)"
fi

# ============================================================
# 8. ZLE-ПЛАГІНИ
# Обов'язково останніми серед ZLE — вимога zsh-syntax-highlighting.
# ============================================================

if [[ -r "$ZSH_CONFIG_DIR/plugins.zsh" ]]; then
    source "$ZSH_CONFIG_DIR/plugins.zsh"
else
    print -u2 "zsh: не знайдено $ZSH_CONFIG_DIR/plugins.zsh"
fi

# ============================================================
# 9. ВЛАСНІ КОМАНДИ
# ============================================================

for _zsh_script in "$ZSH_CONFIG_DIR"/scripts/*.zsh(N); do
    source "$_zsh_script"
done
unset _zsh_script

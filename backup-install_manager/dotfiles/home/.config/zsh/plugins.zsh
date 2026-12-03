# ============================================================
# ZSH PLUGINS — ТЕМА
# Підказки команд, Vim Mode та підсвічування синтаксису.
# ============================================================

# ------------------------------------------------------------
# ОСНОВНІ КОЛЬОРИ
# ------------------------------------------------------------

# >>> themes_manager >>>
source "${ZSH_CONFIG_DIR:-/home/roman/.config/zsh}/colors.zsh"
# <<< themes_manager <<<
# typeset -g ZSH_TM_BLUE='#81A1C1'      # Синій

# ============================================================
# ZSH AUTOSUGGESTIONS
# Підказки команд на основі історії.
# ============================================================

if [[ -r /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh ]]; then
    # Колір тексту запропонованої команди.
    ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=${ZSH_TM_GRAY}"

    source /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh
fi

# ============================================================
# ZSH VIM MODE
# Vim-керування командним рядком та індикатор режиму.
# ============================================================

UP_VIM_MODE=false
if [[ "$UP_VIM_MODE" == "true" && -r "$ZSH_CONFIG_DIR/plugins/zsh-vim-mode/zsh-vim-mode.plugin.zsh" ]]; then

    KEYTIMEOUT=30
    VIM_MODE_INITIAL_KEYMAP=viins
    VIM_MODE_TRACK_KEYMAP=yes

    MODE_INDICATOR_VIINS="%F{${ZSH_TM_GREEN}}[INSERT]%f"
    MODE_INDICATOR_VICMD="%F{${ZSH_TM_PURPLE}}[NORMAL]%f"
    MODE_INDICATOR_REPLACE="%F{${ZSH_TM_YELLOW}}[REPLACE]%f"
    MODE_INDICATOR_SEARCH="%F{${ZSH_TM_CYAN}}[SEARCH]%f"
    MODE_INDICATOR_VISUAL="%F{${ZSH_TM_MAGENTA}}[VISUAL]%f"
    MODE_INDICATOR_VLINE="%F{${ZSH_TM_MAGENTA}}[V-LINE]%f"

    MODE_CURSOR_VIINS='steady bar'
    MODE_CURSOR_VICMD='steady block'
    MODE_CURSOR_REPLACE='steady underline'

    source "$ZSH_CONFIG_DIR/plugins/zsh-vim-mode/zsh-vim-mode.plugin.zsh"

    # Ініціалізація індикатора режиму
    UP_VIM_MODE_PROMPT=true
    if [[ "$UP_VIM_MODE_PROMPT" == "true" ]]; then
        MODE_INDICATOR_PROMPT="${vim_mode_indicator_pfx}${MODE_INDICATOR_VIINS}"

        # Встановлення актуального режиму
        vim-mode-update-prompt "$KEYMAP"

        setopt PROMPT_SUBST
        # Додаємо індикатор режиму до правого промпта Starship.
        # Змінна MODE_INDICATOR_PROMPT оновлюється самим плагіном.
        RPS1="${RPS1} \${MODE_INDICATOR_PROMPT}"
    fi
fi

# ============================================================
# ЗАВАНТАЖЕННЯ SYNTAX HIGHLIGHTING
# Завантажується останнім серед ZLE-плагінів.
# ============================================================

if [[ -r /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
    # Підсвічування синтаксису команд.
    # Створити асоціативний масив стилів.
    typeset -gA ZSH_HIGHLIGHT_STYLES
    # КОМАНДИ
    # Звичайні команди.
    ZSH_HIGHLIGHT_STYLES[command]="fg=${ZSH_TM_GREEN},bold"
    # Вбудовані команди ZSH.
    ZSH_HIGHLIGHT_STYLES[builtin]="fg=${ZSH_TM_GREEN}"
    # Функції.
    ZSH_HIGHLIGHT_STYLES[function]="fg=${ZSH_TM_GREEN}"
    # Аліаси.
    ZSH_HIGHLIGHT_STYLES[alias]="fg=${ZSH_TM_CYAN}"
    # Попередні команди та модифікатори.
    ZSH_HIGHLIGHT_STYLES[precommand]="fg=${ZSH_TM_GREEN}"
    # Команди з кешу ZSH.
    ZSH_HIGHLIGHT_STYLES['hashed-command']="fg=${ZSH_TM_GREEN}"
    # Невідомі команди та помилкові токени.
    ZSH_HIGHLIGHT_STYLES['unknown-token']="fg=${ZSH_TM_RED},bold"
    # ПАРАМЕТРИ КОМАНД
    # Параметри з одним дефісом: -S, -R, -h.
    ZSH_HIGHLIGHT_STYLES['single-hyphen-option']="fg=${ZSH_TM_CYAN}"
    # Параметри з двома дефісами: --help, --needed.
    ZSH_HIGHLIGHT_STYLES['double-hyphen-option']="fg=${ZSH_TM_CYAN}"
    # ШЛЯХИ ТА ФАЙЛИ
    # Існуючі шляхи до файлів і каталогів.
    ZSH_HIGHLIGHT_STYLES[path]="fg=${ZSH_TM_BLUE}"
    # Частини шляхів, які ще не завершені.
    ZSH_HIGHLIGHT_STYLES[path_prefix]="fg=${ZSH_TM_BLUE}"
    # Роздільники шляхів.
    ZSH_HIGHLIGHT_STYLES[path_pathseparator]="fg=${ZSH_TM_CYAN}"
    # Роздільники незавершених шляхів.
    ZSH_HIGHLIGHT_STYLES[path_prefix_pathseparator]="fg=${ZSH_TM_CYAN}"
    # ТЕКСТОВІ АРГУМЕНТИ
    # Аргументи в одинарних лапках.
    ZSH_HIGHLIGHT_STYLES['single-quoted-argument']="fg=${ZSH_TM_YELLOW}"
    # Аргументи в подвійних лапках.
    ZSH_HIGHLIGHT_STYLES['double-quoted-argument']="fg=${ZSH_TM_YELLOW}"
    # Аргументи у форматі $'...'.
    ZSH_HIGHLIGHT_STYLES['dollar-quoted-argument']="fg=${ZSH_TM_YELLOW}"
    # Незакриті одинарні лапки.
    ZSH_HIGHLIGHT_STYLES['single-quoted-argument-unclosed']="fg=${ZSH_TM_RED},bold"
    # Незакриті подвійні лапки.
    ZSH_HIGHLIGHT_STYLES['double-quoted-argument-unclosed']="fg=${ZSH_TM_RED},bold"
    # ЗМІННІ ТА ПРИСВОЮВАННЯ
    # Присвоювання змінних: NAME=value.
    ZSH_HIGHLIGHT_STYLES[assign]="fg=${ZSH_TM_ORANGE}"
    # Змінні всередині подвійних лапок: "$HOME".
    ZSH_HIGHLIGHT_STYLES['dollar-double-quoted-argument']="fg=${ZSH_TM_ORANGE}"
    # Екрановані символи всередині подвійних лапок.
    ZSH_HIGHLIGHT_STYLES['back-double-quoted-argument']="fg=${ZSH_TM_TEAL}"
    # Екрановані символи всередині $'...'.
    ZSH_HIGHLIGHT_STYLES['back-dollar-quoted-argument']="fg=${ZSH_TM_TEAL}"
    # ЗАРЕЗЕРВОВАНІ СЛОВА ZSH
    # Керуючі конструкції: if, then, else, fi, for, while.
    ZSH_HIGHLIGHT_STYLES['reserved-word']="fg=${ZSH_TM_DARK_BLUE},bold"
    # ОПЕРАТОРИ
    # Роздільники команд: ;, &&, ||, |.
    ZSH_HIGHLIGHT_STYLES[commandseparator]="fg=${ZSH_TM_TEAL},bold"
    # Перенаправлення введення та виведення: >, >>, <.
    ZSH_HIGHLIGHT_STYLES[redirection]="fg=${ZSH_TM_TEAL}"
    # Шаблони пошуку: *, ?, [abc].
    ZSH_HIGHLIGHT_STYLES[globbing]="fg=${ZSH_TM_PURPLE}"
    # Підстановка команд: $(...).
    ZSH_HIGHLIGHT_STYLES['command-substitution']="fg=${ZSH_TM_TEAL}"
    # Дужки підстановки команд.
    ZSH_HIGHLIGHT_STYLES['command-substitution-delimiter']="fg=${ZSH_TM_CYAN}"
    # ІСТОРІЯ КОМАНД ТА КОМЕНТАРІ
    # Розширення історії: !команда.
    ZSH_HIGHLIGHT_STYLES['history-expansion']="fg=${ZSH_TM_PURPLE}"
    # Коментарі.
    ZSH_HIGHLIGHT_STYLES[comment]="fg=${ZSH_TM_GRAY}"
    # ІНШІ ЕЛЕМЕНТИ
    # Звичайний текст, для якого немає окремого стилю.
    ZSH_HIGHLIGHT_STYLES[default]="fg=${ZSH_TM_WHITE}"
    # Іменовані файлові дескриптори.
    ZSH_HIGHLIGHT_STYLES['named-fd']="fg=${ZSH_TM_ORANGE}"
    # Числові файлові дескриптори.
    ZSH_HIGHLIGHT_STYLES['numeric-fd']="fg=${ZSH_TM_PURPLE}"

    source /usr/share/zsh/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
fi

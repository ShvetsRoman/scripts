#!/usr/bin/env bash
# ============================================================
# Snapper — встановлення та налаштування в Arch Linux
#
# Керування Btrfs-знімками root та /home.
# snap-pac зберігається для автоматичного створення pre/post.
#
# Скрипт:
#   - встановлює потрібні пакети;
#   - створює відсутні конфігурації Snapper;
#   - налаштовує політики знімків;
#   - керує розкладом systemd-таймерів;
#   - налаштовує snapper-watch.service;
#   - за потреби налаштовує grub-btrfsd.
#
# Скрипт не створює резервних копій конфігурацій
# і самостійно не видаляє Btrfs-знімки.
#
# Логер вбудований. Залежність від logger.sh відсутня.
# ============================================================

set -Eeuo pipefail

DRY_RUN=false

# ==================== ВЛАСНИЙ КОЛЬОРОВИЙ ЛОГЕР =============

# Кольори використовуються лише для інтерактивного термінала.
# NO_COLOR і TERM=dumb примусово вимикають кольори.

LOG_COLOR_ENABLED=false

if [[ -t 2 ]] &&
    [[ -z ${NO_COLOR:-} ]] &&
    [[ ${TERM:-dumb} != dumb ]]; then
    LOG_COLOR_ENABLED=true
fi

LOG_COLOR_RESET=''
LOG_COLOR_INFO=''
LOG_COLOR_SUCCESS=''
LOG_COLOR_WARNING=''
LOG_COLOR_ERROR=''
LOG_COLOR_DEBUG=''

if [[ $LOG_COLOR_ENABLED == true ]]; then
    LOG_COLOR_RESET=$'\033[0m'
    LOG_COLOR_INFO=$'\033[34m'
    LOG_COLOR_SUCCESS=$'\033[32m'
    LOG_COLOR_WARNING=$'\033[33m'
    LOG_COLOR_ERROR=$'\033[31m'
    LOG_COLOR_DEBUG=$'\033[36m'
fi

log_message() {
    local level=$1
    local color=''
    shift

    case $level in
        INFO)
            color=$LOG_COLOR_INFO
            ;;
        SUCCESS)
            color=$LOG_COLOR_SUCCESS
            ;;
        WARNING)
            color=$LOG_COLOR_WARNING
            ;;
        ERROR)
            color=$LOG_COLOR_ERROR
            ;;
        DEBUG)
            color=$LOG_COLOR_DEBUG
            ;;
    esac

    printf '[%s] [%s%s%s] %s\n' \
        "$(date '+%Y-%m-%d %H:%M:%S')" \
        "$color" \
        "$level" \
        "$LOG_COLOR_RESET" \
        "$*" >&2
}

log() {
    log_message INFO "$@"
}

ok() {
    log_message SUCCESS "$@"
}

warn() {
    log_message WARNING "$@"
}

log_error() {
    log_message ERROR "$@"
}

debug() {
    log_message DEBUG "$@"
}

die() {
    log_error "$@"
    exit 1
}

# ==================== СЛУЖБОВІ ЗМІННІ =======================

declare -a TEMP_FILES=()
declare -a TIMELINE_DROPINS_TO_REMOVE=()
declare -a CLEANUP_DROPINS_TO_REMOVE=()

SYSTEMD_UNIT_DIR=${SYSTEMD_UNIT_DIR:-/etc/systemd/system}
SNAPPER_CONFIG_DIR=${SNAPPER_CONFIG_DIR:-/etc/snapper/configs}

TIMER_DROPIN_MARKER='# Єдиний розклад, керований setup-snapper.sh.'
TIMER_DROPIN_FILENAME='zz-setup-snapper-schedule.conf'

# ==================== ОЧИЩЕННЯ ==============================

register_temp() {
    TEMP_FILES+=("$1")
}

cleanup_temps() {
    local file

    for file in "${TEMP_FILES[@]}"; do
        [[ -n $file ]] || continue
        rm -f -- "$file"
    done

    TEMP_FILES=()
}

# ==================== НАЛАШТУВАННЯ ==========================

INSTALL_PACKAGES=true
INSTALL_SNAP_PAC=true
INSTALL_INOTIFY_TOOLS=true

SNAPPER_WATCH_ENABLED=true
SNAPPER_WATCH_DEBOUNCE=60

INSTALL_GRUB_BTRFS=true
ENABLE_GRUB_BTRFSD=true

CREATE_MISSING_CONFIGS=true

CONFIGS=(root home)
declare -A CONFIG_PATHS=(
    [root]="/"
    [home]="/home"
)

TIMELINE_ENABLED=true
TIMELINE_CALENDAR='Mon *-*-* 00:15:00'
TIMELINE_PERSISTENT=true

CLEANUP_ENABLED=true
CLEANUP_CALENDAR='Mon *-*-* 00:30:00'
CLEANUP_PERSISTENT=true

TIMER_ACCURACY='5min'

TIMELINE_CREATE='yes'
TIMELINE_CLEANUP='yes'
TIMELINE_MIN_AGE=3600
TIMELINE_LIMIT_HOURLY=0
TIMELINE_LIMIT_DAILY=0
TIMELINE_LIMIT_WEEKLY=4
TIMELINE_LIMIT_MONTHLY=0
TIMELINE_LIMIT_YEARLY=0

NUMBER_CLEANUP='yes'
NUMBER_MIN_AGE=3600
NUMBER_LIMIT='4'
NUMBER_LIMIT_IMPORTANT='2'

EMPTY_PRE_POST_CLEANUP='yes'
EMPTY_PRE_POST_MIN_AGE=3600

# Максимальне значення для числових параметрів.
MAX_INTEGER=2147483647

# ==================== БАЗОВІ ПЕРЕВІРКИ ======================

require_base_commands() {
    command -v pacman >/dev/null 2>&1 ||
        die 'Цей скрипт призначений для Arch Linux і pacman.'

    command -v systemctl >/dev/null 2>&1 ||
        die 'Не знайдено systemctl.'

    command -v systemd-analyze >/dev/null 2>&1 ||
        die 'Не знайдено systemd-analyze.'

    command -v date >/dev/null 2>&1 ||
        die 'Не знайдено date.'

    command -v awk >/dev/null 2>&1 ||
        die 'Не знайдено awk.'

    command -v grep >/dev/null 2>&1 ||
        die 'Не знайдено grep.'

    command -v mktemp >/dev/null 2>&1 ||
        die 'Не знайдено mktemp.'
}

require_root() {
    [[ $EUID -eq 0 ]] ||
        die 'Запусти скрипт із правами адміністратора: sudo ./setup-snapper.sh'

    require_base_commands
}

# ==================== ПЕРЕВІРКА ЗНАЧЕНЬ =====================

check_bool() {
    local name=$1
    local value=$2

    [[ $value == true || $value == false ]] ||
        die "$name повинен мати значення true або false."
}

check_yes_no() {
    local name=$1
    local value=$2

    [[ $value == yes || $value == no ]] ||
        die "$name повинен мати значення yes або no."
}

check_nonnegative_integer() {
    local name=$1
    local value=$2
    local number

    [[ $value =~ ^[0-9]+$ ]] ||
        die "$name має бути невід'ємним цілим числом."

    number=$((10#$value))

    ((number <= MAX_INTEGER)) ||
        die "$name перевищує допустиме значення $MAX_INTEGER."
}

check_limit() {
    local name=$1
    local value=$2
    local first second

    [[ $value =~ ^[0-9]+(-[0-9]+)?$ ]] ||
        die "Некоректне значення $name: $value"

    if [[ $value == *-* ]]; then
        first=${value%-*}
        second=${value#*-}

        check_nonnegative_integer "$name (початок діапазону)" "$first"
        check_nonnegative_integer "$name (кінець діапазону)" "$second"

        ((10#$first <= 10#$second)) ||
            die "$name: початок діапазону більший за кінець."
    else
        check_nonnegative_integer "$name" "$value"
    fi
}

array_contains() {
    local -n array=$1
    local needle=$2
    local entry

    for entry in "${array[@]}"; do
        [[ $entry == "$needle" ]] && return 0
    done

    return 1
}

normalize_path() {
    readlink -f -- "$1"
}

# ==================== SNAPper CONFIG ========================

# Отримує фактичний SUBVOLUME із конфігурації Snapper.
snapper_subvolume() {
    local config=$1

    snapper -c "$config" get-config 2>/dev/null |
        awk -F'│' '
            $1 ~ /^[[:space:]]*SUBVOLUME[[:space:]]*$/ {
                value = $2
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
                print value
                exit
            }
        '
}

# Перевіряє відповідність фактичного підтома очікуваному шляху.
validate_config_subvolume() {
    local config=$1
    local expected_path=$2
    local actual_path
    local expected_real
    local actual_real

    [[ -n $expected_path ]] || return 0

    actual_path=$(snapper_subvolume "$config")

    [[ -n $actual_path ]] ||
        die "Не вдалося отримати SUBVOLUME для конфігурації $config."

    [[ -d $expected_path ]] ||
        die "Шлях для конфігурації $config не існує: $expected_path"

    expected_real=$(normalize_path "$expected_path") ||
        die "Не вдалося визначити фактичний шлях: $expected_path"

    actual_real=$(normalize_path "$actual_path") ||
        die "Не вдалося визначити SUBVOLUME: $actual_path"

    [[ $expected_real == "$actual_real" ]] ||
        die "Конфігурація $config вказує на $actual_path, очікувався $expected_path."
}

# ==================== ЗАГАЛЬНА ВАЛІДАЦІЯ ====================

validate() {
    local name
    local config
    local path
    local -A seen_configs=()

    for name in \
        INSTALL_PACKAGES \
        INSTALL_SNAP_PAC \
        INSTALL_INOTIFY_TOOLS \
        SNAPPER_WATCH_ENABLED \
        INSTALL_GRUB_BTRFS \
        ENABLE_GRUB_BTRFSD \
        CREATE_MISSING_CONFIGS \
        TIMELINE_ENABLED \
        TIMELINE_PERSISTENT \
        CLEANUP_ENABLED \
        CLEANUP_PERSISTENT; do

        check_bool "$name" "${!name}"
    done

    if [[ $ENABLE_GRUB_BTRFSD == true &&
        $INSTALL_GRUB_BTRFS == false ]]; then

        pacman -Q grub-btrfs >/dev/null 2>&1 ||
            die 'ENABLE_GRUB_BTRFSD=true, але grub-btrfs не встановлений і INSTALL_GRUB_BTRFS=false.'
    fi

    if [[ $INSTALL_PACKAGES == false ]]; then
        if [[ $INSTALL_SNAP_PAC == true ]] &&
            ! pacman -Qq snap-pac >/dev/null 2>&1; then
            die 'INSTALL_SNAP_PAC=true, але snap-pac не встановлений.'
        fi

        if [[ $SNAPPER_WATCH_ENABLED == true ]] &&
            ! command -v inotifywait >/dev/null 2>&1; then
            die 'Для watcher потрібен inotify-tools.'
        fi

        if [[ $INSTALL_GRUB_BTRFS == true ]] &&
            ! pacman -Qq grub-btrfs >/dev/null 2>&1; then
            die 'grub-btrfs не встановлений, а INSTALL_PACKAGES=false.'
        fi
    fi

    ((${#CONFIGS[@]} > 0)) ||
        die 'Масив CONFIGS не може бути порожнім.'

    for config in "${CONFIGS[@]}"; do
        [[ $config =~ ^[a-zA-Z0-9_-]+$ ]] ||
            die "Некоректна назва конфігурації: $config"

        [[ -z ${seen_configs[$config]:-} ]] ||
            die "Конфігурація $config вказана повторно."

        seen_configs[$config]=1

        path=${CONFIG_PATHS[$config]:-}

        if [[ $CREATE_MISSING_CONFIGS == true ]]; then
            [[ -n $path && $path == /* ]] ||
                die "Для $config потрібно задати абсолютний шлях у CONFIG_PATHS."
        elif [[ -n $path && $path != /* ]]; then
            die "CONFIG_PATHS[$config] має бути абсолютним шляхом."
        fi
    done

    for name in \
        TIMELINE_MIN_AGE \
        NUMBER_MIN_AGE \
        EMPTY_PRE_POST_MIN_AGE \
        SNAPPER_WATCH_DEBOUNCE; do

        check_nonnegative_integer "$name" "${!name}"
    done

    for name in \
        TIMELINE_LIMIT_HOURLY \
        TIMELINE_LIMIT_DAILY \
        TIMELINE_LIMIT_WEEKLY \
        TIMELINE_LIMIT_MONTHLY \
        TIMELINE_LIMIT_YEARLY \
        NUMBER_LIMIT \
        NUMBER_LIMIT_IMPORTANT; do

        check_limit "$name" "${!name}"
    done

    check_yes_no TIMELINE_CREATE "$TIMELINE_CREATE"
    check_yes_no TIMELINE_CLEANUP "$TIMELINE_CLEANUP"
    check_yes_no NUMBER_CLEANUP "$NUMBER_CLEANUP"
    check_yes_no EMPTY_PRE_POST_CLEANUP "$EMPTY_PRE_POST_CLEANUP"

    [[ $TIMER_ACCURACY =~ ^[0-9]+(ms|s|min|h|d|us|ns)$ ]] ||
        die 'Некоректний TIMER_ACCURACY.'

    if [[ $SNAPPER_WATCH_ENABLED == true ]]; then
        ((10#$SNAPPER_WATCH_DEBOUNCE >= 1)) ||
            die 'SNAPPER_WATCH_DEBOUNCE має бути не менше 1 секунди.'

        ((10#$SNAPPER_WATCH_DEBOUNCE <= 86400)) ||
            die 'SNAPPER_WATCH_DEBOUNCE не може перевищувати 86400 секунд.'
    fi

    if [[ $TIMELINE_ENABLED == true ]]; then
        systemd-analyze calendar "$TIMELINE_CALENDAR" >/dev/null ||
            die "Некоректний TIMELINE_CALENDAR: $TIMELINE_CALENDAR"
    fi

    if [[ $CLEANUP_ENABLED == true ]]; then
        systemd-analyze calendar "$CLEANUP_CALENDAR" >/dev/null ||
            die "Некоректний CLEANUP_CALENDAR: $CLEANUP_CALENDAR"
    fi

    if ! command -v snapper >/dev/null 2>&1; then
        if [[ $DRY_RUN == true ]]; then
            warn 'snapper не встановлений: наявні конфігурації не перевірятимуться.'
        elif [[ $INSTALL_PACKAGES == false ]]; then
            die 'Команду snapper не знайдено. Установи snapper або ввімкни INSTALL_PACKAGES.'
        fi
    fi
}

# ==================== ПАКЕТИ ================================

collect_packages() {
    local -n packages_ref=$1

    packages_ref=(snapper btrfs-progs)

    [[ $INSTALL_SNAP_PAC == true ]] &&
        packages_ref+=(snap-pac)

    [[ $INSTALL_INOTIFY_TOOLS == true ||
        $SNAPPER_WATCH_ENABLED == true ]] &&
        packages_ref+=(inotify-tools)

    [[ $INSTALL_GRUB_BTRFS == true ]] &&
        packages_ref+=(grub-btrfs)

    return 0
}

install_packages() {
    local -a packages=()

    collect_packages packages

    if [[ $INSTALL_PACKAGES == true ]]; then
        log "Встановлення потрібних пакетів: ${packages[*]}"

        pacman -S --needed -- "${packages[@]}"
    else
        log 'Встановлення пакетів вимкнено.'
    fi

    command -v snapper >/dev/null 2>&1 ||
        die 'Команду snapper не знайдено.'

    if pacman -Qq snap-pac >/dev/null 2>&1; then
        ok "snap-pac встановлений: $(pacman -Q snap-pac)"

        if [[ -x /usr/share/libalpm/scripts/snap-pac ]] &&
            [[ -f /usr/share/libalpm/hooks/05-snap-pac-pre.hook ]] &&
            [[ -f /usr/share/libalpm/hooks/zz-snap-pac-post.hook ]]; then

            ok 'Hooks snap-pac для pre/post знайдено.'
        else
            warn 'Пакет snap-pac встановлений, але очікувані hooks або скрипт не знайдені.'
        fi
    else
        warn 'snap-pac не встановлений: автоматичні pre/post не створюватимуться.'
    fi

    if [[ $SNAPPER_WATCH_ENABLED == true ]]; then
        command -v inotifywait >/dev/null 2>&1 ||
            die 'Не знайдено inotifywait.'
    fi
}

# ==================== СТВОРЕННЯ CONFIG ======================

ensure_config() {
    local config=$1
    local path=$2

    if [[ -f ${SNAPPER_CONFIG_DIR}/$config ]]; then
        return 0
    fi

    if [[ $CREATE_MISSING_CONFIGS != true ]]; then
        warn "Конфігурацію $config не знайдено; її пропущено."
        return 1
    fi

    [[ -d $path ]] ||
        die "Каталог для конфігурації $config не існує: $path"

    command -v findmnt >/dev/null 2>&1 ||
        die 'Не знайдено findmnt.'

    command -v btrfs >/dev/null 2>&1 ||
        die 'Не знайдено btrfs.'

    [[ $(findmnt -n -o FSTYPE -T "$path") == btrfs ]] ||
        die "Шлях $path не розташований на Btrfs."

    btrfs subvolume show "$path" >/dev/null 2>&1 ||
        die "Шлях $path не є коренем Btrfs-підтома."

    if [[ -e $path/.snapshots ]]; then
        die "Каталог $path/.snapshots уже існує, але конфігурації немає. Перевір монтування вручну."
    fi

    log "Створення конфігурації Snapper $config для $path."

    snapper -c "$config" create-config "$path"
}

configure_snapper() {
    local config
    local path
    local configured=0

    for config in "${CONFIGS[@]}"; do
        path=${CONFIG_PATHS[$config]:-}

        if ! ensure_config "$config" "$path"; then
            continue
        fi

        validate_config_subvolume "$config" "$path"

        log "Налаштування політик Snapper для $config."

        snapper -c "$config" set-config \
            "TIMELINE_CREATE=$TIMELINE_CREATE" \
            "TIMELINE_CLEANUP=$TIMELINE_CLEANUP" \
            "TIMELINE_MIN_AGE=$TIMELINE_MIN_AGE" \
            "TIMELINE_LIMIT_HOURLY=$TIMELINE_LIMIT_HOURLY" \
            "TIMELINE_LIMIT_DAILY=$TIMELINE_LIMIT_DAILY" \
            "TIMELINE_LIMIT_WEEKLY=$TIMELINE_LIMIT_WEEKLY" \
            "TIMELINE_LIMIT_MONTHLY=$TIMELINE_LIMIT_MONTHLY" \
            "TIMELINE_LIMIT_YEARLY=$TIMELINE_LIMIT_YEARLY" \
            "NUMBER_CLEANUP=$NUMBER_CLEANUP" \
            "NUMBER_MIN_AGE=$NUMBER_MIN_AGE" \
            "NUMBER_LIMIT=$NUMBER_LIMIT" \
            "NUMBER_LIMIT_IMPORTANT=$NUMBER_LIMIT_IMPORTANT" \
            "EMPTY_PRE_POST_CLEANUP=$EMPTY_PRE_POST_CLEANUP" \
            "EMPTY_PRE_POST_MIN_AGE=$EMPTY_PRE_POST_MIN_AGE"

        ((configured += 1))

        ok "Конфігурацію $config оновлено."
    done

    ((configured > 0)) ||
        warn 'Жодну конфігурацію Snapper не було змінено.'
}

# ==================== SYSTEMD DROP-IN =======================

to_systemd_bool() {
    [[ $1 == true ]] && printf 'true' || printf 'false'
}

join_continued_lines() {
    awk '
        {
            line = $0

            if (pending != "") {
                line = pending line
            }

            if (line ~ /\\[[:space:]]*$/) {
                sub(/\\[[:space:]]*$/, "", line)
                pending = line
                next
            }

            pending = ""
            print line
        }

        END {
            if (pending != "") {
                print pending
            }
        }
    ' "$1"
}

# 0 — лише параметри розкладу.
# 1 — немає параметрів розкладу.
# 2 — є сторонні параметри або секції.
is_schedule_only_dropin() {
    local file=$1

    join_continued_lines "$file" | awk '
        /^[[:space:]]*([#;]|$)/ {
            next
        }

        /^[[:space:]]*\[[^]]+\][[:space:]]*$/ {
            section = $0
            gsub(/^[[:space:]]*\[/, "", section)
            gsub(/\][[:space:]]*$/, "", section)

            if (section != "Timer") {
                has_unknown = 1
            }

            next
        }

        {
            line = $0
            sub(/[[:space:]]*=.*/, "", line)

            key = line
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)

            if (key ~ /^(OnCalendar|OnActiveSec|OnBootSec|OnStartupSec|OnUnitActiveSec|OnUnitInactiveSec|OnClockChange|OnTimezoneChange|Persistent|AccuracySec|RandomizedDelaySec|FixedRandomDelay|WakeSystem|DeferReactivation)$/) {
                has_schedule = 1

                if (section != "Timer") {
                    has_unknown = 1
                }
            } else {
                has_unknown = 1
            }
        }

        END {
            if (!has_schedule) {
                exit 1
            }

            if (has_unknown) {
                exit 2
            }

            exit 0
        }
    '
}

# Безпечна перевірка маркерів власності.
# Порожній legacy-маркер ніколи не передається до grep.
file_has_managed_marker() {
    local file=$1
    local current_marker=$2
    local legacy_marker=${3:-}

    [[ -f $file && ! -L $file ]] || return 1

    if grep -qF -- "$current_marker" "$file"; then
        return 0
    fi

    if [[ -n $legacy_marker ]] &&
        grep -qF -- "$legacy_marker" "$file"; then
        return 0
    fi

    return 1
}

collect_timer_dropins() {
    local unit=$1
    local dir="${SYSTEMD_UNIT_DIR}/${unit}.d"
    local file
    local status
    local nullglob_was_set=0
    local -a files=()

    if [[ $unit == snapper-timeline.timer ]]; then
        TIMELINE_DROPINS_TO_REMOVE=()
    else
        CLEANUP_DROPINS_TO_REMOVE=()
    fi

    [[ -d $dir ]] || return 0

    if shopt -q nullglob; then
        nullglob_was_set=1
    fi

    shopt -s nullglob
    files=("$dir"/*.conf)

    if [[ $nullglob_was_set == 0 ]]; then
        shopt -u nullglob
    fi

    for file in "${files[@]}"; do
        [[ -f $file && ! -L $file ]] || continue

        status=0
        is_schedule_only_dropin "$file" || status=$?

        if file_has_managed_marker "$file" "$TIMER_DROPIN_MARKER"; then
            case $status in
                0)
                    if [[ $unit == snapper-timeline.timer ]]; then
                        TIMELINE_DROPINS_TO_REMOVE+=("$file")
                    else
                        CLEANUP_DROPINS_TO_REMOVE+=("$file")
                    fi
                    ;;
                2)
                    die "Drop-in $file має маркер скрипту, але містить сторонні параметри. Виправ файл вручну."
                    ;;
                *)
                    warn "Власний drop-in не є schedule-only; залишено без змін: $file"
                    ;;
            esac
        else
            case $status in
                0)
                    warn "Сторонній schedule-only drop-in залишено без змін: $file"
                    ;;
                2)
                    warn "Сторонній змішаний drop-in залишено без змін: $file"
                    ;;
            esac
        fi
    done
}

timer_dropin_path() {
    local unit=$1

    printf '%s/%s.d/%s\n' \
        "$SYSTEMD_UNIT_DIR" \
        "$unit" \
        "$TIMER_DROPIN_FILENAME"
}

prepare_timer_override() {
    local unit=$1
    local calendar=$2
    local persistent=$3
    local dir="${SYSTEMD_UNIT_DIR}/${unit}.d"
    local temp

    [[ -f /usr/lib/systemd/system/$unit ||
        -f ${SYSTEMD_UNIT_DIR}/$unit ]] ||
        die "Не знайдено systemd unit: $unit"

    install -d -m 0755 -- "$dir"

    temp=$(mktemp "${dir}/.zz-setup-snapper.XXXXXX")
    register_temp "$temp"

    cat >"$temp" <<EOF_TIMER
$TIMER_DROPIN_MARKER
[Timer]
OnCalendar=
OnActiveSec=
OnBootSec=
OnStartupSec=
OnUnitActiveSec=
OnUnitInactiveSec=
OnClockChange=false
OnTimezoneChange=false

OnCalendar=$calendar
Persistent=$persistent
AccuracySec=$TIMER_ACCURACY
EOF_TIMER

    chmod 0644 "$temp"

    printf '%s\n' "$temp"
}

configure_timers() {
    local file
    local timeline_temp
    local cleanup_temp
    local timeline_target
    local cleanup_target

    collect_timer_dropins snapper-timeline.timer
    collect_timer_dropins snapper-cleanup.timer

    timeline_target=$(timer_dropin_path snapper-timeline.timer)
    cleanup_target=$(timer_dropin_path snapper-cleanup.timer)

    if [[ -e $timeline_target || -L $timeline_target ]]; then
        array_contains TIMELINE_DROPINS_TO_REMOVE "$timeline_target" ||
            die "Цільовий файл $timeline_target існує та не належить скрипту."
    fi

    if [[ -e $cleanup_target || -L $cleanup_target ]]; then
        array_contains CLEANUP_DROPINS_TO_REMOVE "$cleanup_target" ||
            die "Цільовий файл $cleanup_target існує та не належить скрипту."
    fi

    # Обидва нові файли готуються до видалення старих.
    timeline_temp=$(prepare_timer_override \
        snapper-timeline.timer \
        "$TIMELINE_CALENDAR" \
        "$(to_systemd_bool "$TIMELINE_PERSISTENT")")

    cleanup_temp=$(prepare_timer_override \
        snapper-cleanup.timer \
        "$CLEANUP_CALENDAR" \
        "$(to_systemd_bool "$CLEANUP_PERSISTENT")")

    # Атомарна заміна цільових файлів.
    # Старі власні файли з іншими назвами прибираються після заміни.
    mv -f -- "$timeline_temp" "$timeline_target"
    mv -f -- "$cleanup_temp" "$cleanup_target"

    for file in "${TIMELINE_DROPINS_TO_REMOVE[@]}"; do
        [[ $file == "$timeline_target" ]] && continue

        log "Видалення старого власного drop-in: $file"
        rm -f -- "$file"
    done

    for file in "${CLEANUP_DROPINS_TO_REMOVE[@]}"; do
        [[ $file == "$cleanup_target" ]] && continue

        log "Видалення старого власного drop-in: $file"
        rm -f -- "$file"
    done

    ok "Створено розклад timeline: $TIMELINE_CALENDAR."
    ok "Створено розклад cleanup: $CLEANUP_CALENDAR."

    systemctl daemon-reload

    if [[ $TIMELINE_ENABLED == true ]]; then
        systemctl enable snapper-timeline.timer
        systemctl restart snapper-timeline.timer

        ok 'Таймер timeline увімкнено та перезапущено.'
    else
        systemctl disable --now snapper-timeline.timer

        warn 'Таймер timeline вимкнено.'
    fi

    if [[ $CLEANUP_ENABLED == true ]]; then
        systemctl enable snapper-cleanup.timer
        systemctl restart snapper-cleanup.timer

        ok 'Таймер cleanup увімкнено та перезапущено.'
    else
        systemctl disable --now snapper-cleanup.timer

        warn 'Таймер cleanup вимкнено.'
    fi

    if [[ $ENABLE_GRUB_BTRFSD == true ]]; then
        systemctl list-unit-files grub-btrfsd.service --no-legend 2>/dev/null |
            grep -q '^grub-btrfsd.service' ||
            die 'Службу grub-btrfsd.service не знайдено.'

        systemctl enable --now grub-btrfsd.service

        ok 'Службу grub-btrfsd увімкнено.'
    fi
}

# ============================================================
# SNAPper WATCHER
# ============================================================

configure_snapper_watch() {
    local unit_file="${SYSTEMD_UNIT_DIR}/snapper-watch.service"
    local script_file='/usr/local/libexec/snapper-watch.sh'

    local unit_marker='# Керування snapper-watch.service: setup-snapper.sh.'
    local script_marker='# Керування snapper-watch helper: setup-snapper.sh.'
    local legacy_unit_marker='# Керування snapper-watch.service: setup-snapper-weekly.sh.'

    local config
    local path
    local subvolume
    local snapshots_dir
    local temp

    local -a watch_paths=()

    if [[ $SNAPPER_WATCH_ENABLED != true ]]; then
        if [[ -e $unit_file || -L $unit_file ]]; then
            if file_has_managed_marker \
                "$unit_file" "$unit_marker" "$legacy_unit_marker"; then

                systemctl disable --now snapper-watch.service

                ok 'snapper-watch.service вимкнено; файли залишено.'
            else
                log 'Сторонню snapper-watch.service не змінюємо.'
            fi
        else
            log 'snapper-watch не встановлено.'
        fi

        return 0
    fi

    command -v inotifywait >/dev/null 2>&1 ||
        die 'Для snapper-watch потрібен inotify-tools.'

    for config in "${CONFIGS[@]}"; do
        [[ -f ${SNAPPER_CONFIG_DIR}/$config ]] || continue

        path=${CONFIG_PATHS[$config]:-}
        subvolume=$(snapper_subvolume "$config")

        if [[ -n $subvolume ]]; then
            path=$subvolume
        fi

        [[ -n $path ]] || {
            warn "Не вдалося визначити шлях для $config."
            continue
        }

        if [[ $path == '/' ]]; then
            snapshots_dir='/.snapshots'
        else
            snapshots_dir="${path%/}/.snapshots"
        fi

        if [[ -d $snapshots_dir ]]; then
            if ! array_contains watch_paths "$snapshots_dir"; then
                watch_paths+=("$snapshots_dir")
            fi
        else
            warn "Каталог $snapshots_dir не знайдено; пропущено."
        fi
    done

    ((${#watch_paths[@]} > 0)) ||
        die 'Не знайдено жодного доступного каталогу .snapshots.'

    # Захист від перезапису сторонньої systemd-служби.
    if [[ -e $unit_file || -L $unit_file ]]; then
        file_has_managed_marker \
            "$unit_file" "$unit_marker" "$legacy_unit_marker" ||
            die "$unit_file існує та не належить цьому скрипту."
    fi

    # Захист від перезапису стороннього helper.
    if [[ -e $script_file || -L $script_file ]]; then
        file_has_managed_marker \
            "$script_file" "$script_marker" ||
            die "$script_file існує та не належить цьому скрипту."
    fi

    install -d -m 0755 /usr/local/libexec

    # --------------------------------------------------------
    # Генерація watcher helper
    # --------------------------------------------------------

    temp=$(mktemp /usr/local/libexec/.snapper-watch.XXXXXX)
    register_temp "$temp"

    {
        printf '%s\n' '#!/usr/bin/env bash' "$script_marker" 'set -Eeuo pipefail' ''

        printf 'WATCH_PATHS=('
        printf ' %q' "${watch_paths[@]}"
        printf ' )\n'

        cat <<'WATCH_SCRIPT'

# Перевіряє, чи info.xml містить повне значення типу знімка.
snapshot_type() {
    local info_file=$1

    [[ -f $info_file ]] || return 1

    if grep -Eq '<type>[[:space:]]*post[[:space:]]*</type>' "$info_file"; then
        printf 'post\n'
        return 0
    fi

    if grep -Eq '<type>[[:space:]]*pre[[:space:]]*</type>' "$info_file"; then
        printf 'pre\n'
        return 0
    fi

    return 1
}

# Чекає на появу завершеного info.xml.
# Після появи коректного type перевіряє стабільність файлу.
wait_for_info_xml() {
    local info_file=$1
    local previous=''
    local current=''
    local type=''
    local attempt

    for ((attempt = 0; attempt < 1200; attempt++)); do
        if [[ -f $info_file ]]; then
            type=$(snapshot_type "$info_file" 2>/dev/null || true)

            if [[ -n $type ]]; then
                current=$(stat -c '%s:%y' -- "$info_file" 2>/dev/null || true)

                if [[ -n $current && $current == "$previous" ]]; then
                    printf '%s\n' "$type"
                    return 0
                fi

                previous=$current
            else
                previous=''
            fi
        else
            previous=''
        fi

        sleep 0.1
    done

    printf '[snapper-watch] Час очікування info.xml вичерпано: %s\n' \
        "$info_file" >&2

    return 1
}

# Обробляє один каталог знімка.
process_snapshot_dir() {
    local snapshot_dir=$1
    local snapshot_name=${snapshot_dir##*/}
    local info_file="${snapshot_dir}/info.xml"
    local type=''

    [[ $snapshot_name =~ ^[0-9]+$ ]] || return 1
    [[ -d $snapshot_dir ]] || return 1

    type=$(wait_for_info_xml "$info_file") || return 1

    [[ $type == post ]] || return 1

    printf '[snapper-watch] Виявлено post-знімок: %s\n' "$snapshot_dir"

    return 0
}

# Запускає штатний cleanup через systemd.
run_cleanup() {
    local status=0

    printf '[snapper-watch] Період тиші завершено. Запускаю cleanup.\n'

    if systemctl start snapper-cleanup.service; then
        printf '[snapper-watch] snapper-cleanup.service успішно завершився.\n'
        return 0
    else
        status=$?
    fi

    printf '[snapper-watch] Помилка запуску snapper-cleanup.service (код %s).\n' \
        "$status" >&2

    return "$status"
}

# ------------------------------------------------------------
# Моніторинг
#
# ВАЖЛИВО:
#   - не використовуємо --recursive;
#   - відстежуємо лише верхній рівень .snapshots;
#   - не створюємо watches для вмісту Btrfs snapshot/;
#   - info.xml перевіряється після появи каталогу.
# ------------------------------------------------------------

debounce=${SNAPPER_WATCH_DEBOUNCE:-60}

set +e

inotifywait \
    --monitor \
    --quiet \
    --event create \
    --event moved_to \
    --format '%w%f' \
    "${WATCH_PATHS[@]}" |
    while IFS= read -r snapshot_dir; do

        if ! process_snapshot_dir "$snapshot_dir"; then
            continue
        fi

        deadline=$((SECONDS + 10#$debounce))

        while true; do
            remaining=$((deadline - SECONDS))

            if ((remaining <= 0)); then
                break
            fi

            next_snapshot_dir=''

            if IFS= read -r -t "$remaining" next_snapshot_dir; then
                if process_snapshot_dir "$next_snapshot_dir"; then
                    printf '[snapper-watch] Додатковий post-знімок: %s\n' \
                        "$next_snapshot_dir"

                    deadline=$((SECONDS + 10#$debounce))
                fi
            else
                read_status=$?

                if ((read_status > 128)); then
                    break
                fi

                printf '[snapper-watch] Потік inotifywait завершився неочікувано.\n' >&2
                exit 1
            fi
        done

        run_cleanup
    done

pipeline_status=( "${PIPESTATUS[@]}" )

set -e

inotifywait_status=${pipeline_status[0]:-1}
consumer_status=${pipeline_status[1]:-1}

if ((inotifywait_status != 0)); then
    printf '[snapper-watch] inotifywait завершився з помилкою (код %s).\n' \
        "$inotifywait_status" >&2

    exit "$inotifywait_status"
fi

if ((consumer_status != 0)); then
    printf '[snapper-watch] Обробник подій завершився з помилкою (код %s).\n' \
        "$consumer_status" >&2

    exit "$consumer_status"
fi

WATCH_SCRIPT
    } >"$temp"

    bash -n "$temp" ||
        die 'Синтаксична помилка у згенерованому snapper-watch.sh.'

    grep -qF -- "$script_marker" "$temp" ||
        die 'У згенерованому watcher відсутній маркер власності.'

    chmod 0755 "$temp"
    install -m 0755 "$temp" "$script_file"

    # --------------------------------------------------------
    # Генерація systemd unit
    # --------------------------------------------------------

    temp=$(mktemp "${SYSTEMD_UNIT_DIR}/.snapper-watch.XXXXXX")
    register_temp "$temp"

    cat >"$temp" <<EOF_WATCH_UNIT
$unit_marker
[Unit]
Description=Snapper event watcher for automatic cleanup
After=local-fs.target

[Service]
Type=simple
Environment=SNAPPER_WATCH_DEBOUNCE=$SNAPPER_WATCH_DEBOUNCE
ExecStart=$script_file
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF_WATCH_UNIT

    chmod 0644 "$temp"
    mv -f -- "$temp" "$unit_file"

    systemctl daemon-reload

    systemctl enable snapper-watch.service
    systemctl restart snapper-watch.service

    ok "snapper-watch.service перезапущено: ${watch_paths[*]}"
    log "Debounce: ${SNAPPER_WATCH_DEBOUNCE} секунд."
    log 'Watcher працює без рекурсивного обходу snapshot/.'
}

# ==================== СТАН СИСТЕМИ ==========================

show_status() {
    local hook

    printf '\n'
    log 'Поточний стан таймерів Snapper:'

    systemctl list-timers --all \
        snapper-timeline.timer \
        snapper-cleanup.timer \
        --no-pager

    printf '\n'
    log 'Стан snapper-watch.service:'

    systemctl status snapper-watch.service --no-pager --full 2>/dev/null ||
        log 'snapper-watch.service не активна або не встановлена.'

    printf '\n'
    log 'Налаштовані конфігурації Snapper:'

    snapper list-configs

    printf '\n'
    log 'Поточні параметри snap-pac:'

    if pacman -Qq snap-pac >/dev/null 2>&1; then
        pacman -Q snap-pac

        printf 'Hooks pre/post:\n'

        for hook in \
            /usr/share/libalpm/hooks/05-snap-pac-pre.hook \
            /usr/share/libalpm/hooks/zz-snap-pac-post.hook; do

            [[ -e $hook ]] && pacman -Qo "$hook" || true
        done
    else
        log 'snap-pac не встановлений.'
    fi

    printf '\n'
    log 'Перевірка календарних розкладів:'

    if [[ $TIMELINE_ENABLED == true ]]; then
        systemd-analyze calendar "$TIMELINE_CALENDAR" --iterations=2
    else
        log 'Timeline вимкнено.'
    fi

    if [[ $CLEANUP_ENABLED == true ]]; then
        systemd-analyze calendar "$CLEANUP_CALENDAR" --iterations=2
    else
        log 'Cleanup вимкнено.'
    fi
}

# ==================== АРГУМЕНТИ =============================

parse_arguments() {
    (($# <= 1)) ||
        die 'Дозволено лише один аргумент: --dry-run або --help.'

    case ${1:-} in
        '')
            ;;
        --dry-run)
            DRY_RUN=true
            ;;
        --help | -h)
            cat <<'HELP'
Використання: sudo ./setup-snapper.sh [--dry-run]

  --dry-run   Перевірити параметри та показати план без змін.
  --help      Показати довідку.
HELP
            exit 0
            ;;
        *)
            die "Невідомий аргумент: $1. Використай --help."
            ;;
    esac
}

# ==================== DRY RUN ===============================

show_dry_run_plan() {
    local file
    local -a packages=()

    collect_packages packages

    collect_timer_dropins snapper-timeline.timer
    collect_timer_dropins snapper-cleanup.timer

    printf '\n'
    log 'DRY-RUN: жодних змін у системі не буде.'

    log "Пакети: ${packages[*]}"
    log "Конфігурації Snapper: ${CONFIGS[*]}"

    log "Timeline: enabled=$TIMELINE_ENABLED, calendar='$TIMELINE_CALENDAR', persistent=$TIMELINE_PERSISTENT"
    log "Cleanup: enabled=$CLEANUP_ENABLED, calendar='$CLEANUP_CALENDAR', persistent=$CLEANUP_PERSISTENT"

    log "Точність таймерів: $TIMER_ACCURACY"

    log "snapper-watch: enabled=$SNAPPER_WATCH_ENABLED, debounce=${SNAPPER_WATCH_DEBOUNCE}s"

    log "grub-btrfsd: enabled=$ENABLE_GRUB_BTRFSD"

    printf '\n'
    log 'Drop-in-файли timeline:'

    if ((${#TIMELINE_DROPINS_TO_REMOVE[@]})); then
        for file in "${TIMELINE_DROPINS_TO_REMOVE[@]}"; do
            printf '  [ВИДАЛИТИ] %s\n' "$file"
        done
    else
        printf '  Старих власних schedule-only файлів немає.\n'
    fi

    printf '  [СТВОРИТИ/ОНОВИТИ] %s\n' \
        "$(timer_dropin_path snapper-timeline.timer)"

    printf '\n'
    log 'Drop-in-файли cleanup:'

    if ((${#CLEANUP_DROPINS_TO_REMOVE[@]})); then
        for file in "${CLEANUP_DROPINS_TO_REMOVE[@]}"; do
            printf '  [ВИДАЛИТИ] %s\n' "$file"
        done
    else
        printf '  Старих власних schedule-only файлів немає.\n'
    fi

    printf '  [СТВОРИТИ/ОНОВИТИ] %s\n' \
        "$(timer_dropin_path snapper-cleanup.timer)"

    printf '\n'

    if [[ $SNAPPER_WATCH_ENABLED == true ]]; then
        log 'Файли snapper-watch:'

        printf '  [СТВОРИТИ/ОНОВИТИ] /usr/local/libexec/snapper-watch.sh\n'
        printf '  [СТВОРИТИ/ОНОВИТИ] %s\n' \
            "${SYSTEMD_UNIT_DIR}/snapper-watch.service"

        log 'Моніторинг лише верхнього рівня .snapshots.'
        log 'Рекурсивний обхід snapshot/ не використовується.'
        log "Cleanup після ${SNAPPER_WATCH_DEBOUNCE}s тиші."
    else
        log 'snapper-watch вимкнено.'
    fi

    printf '\n'

    log 'Сторонні drop-in-файли залишаються без змін.'
    log 'Змішані drop-in-файли не видаляються.'
    log 'Політики Snapper були б застосовані до вибраних конфігурацій.'
    log 'snap-pac та його hooks не змінюються.'
    log 'Резервні копії конфігурацій не створюються.'
    log 'Пряме видалення Btrfs-знімків не виконується.'

    ok 'DRY-RUN завершено.'
}

# ==================== MAIN ==================================

main() {
    parse_arguments "$@"

    require_base_commands
    validate

    if [[ $DRY_RUN == true ]]; then
        show_dry_run_plan
        return 0
    fi

    require_root

    install_packages
    configure_snapper
    configure_timers
    configure_snapper_watch
    show_status

    printf '\n'

    ok 'Налаштування Snapper завершено.'
    ok 'snap-pac не видалявся; його hooks не змінювалися.'
    ok 'Резервні копії конфігурацій не створювалися.'
    ok 'Команди прямого видалення знімків не виконувалися.'

    log 'Cleanup надалі працюватиме за налаштованими політиками Snapper.'

    if [[ $SNAPPER_WATCH_ENABLED == true ]]; then
        ok 'snapper-watch.service налаштовано та перезапущено.'
    else
        ok 'snapper-watch вимкнено; сторонні служби не змінювалися.'
    fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    trap cleanup_temps EXIT
    main "$@"
fi

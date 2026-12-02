#!/usr/bin/env bash
# ============================================================
# Snapper — встановлення та налаштування в Arch Linux
# Керування знімками Btrfs для кореневого розділу та /home.
# snap-pac зберігається для автоматичного створення pre/post.
# Скрипт не створює резервних копій і самостійно не видаляє знімки.
# Увімкнена політика cleanup надалі очищає їх за заданими лімітами.
# snapper-watch.service — необов’язкова служба реактивного запуску cleanup.
# Скрипт централізовано керує розкладом двох таймерів і прибирає лише
# старі drop-in-файли, що містять виключно параметри розкладу.
# ============================================================

set -Eeuo pipefail

DRY_RUN=false

declare -a TIMELINE_DROPINS_TO_REMOVE=()
declare -a CLEANUP_DROPINS_TO_REMOVE=()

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
declare -A CONFIG_PATHS=([root]="/" [home]="/home")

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

# ==================== СЛУЖБОВІ ФУНКЦІЇ ======================

if [[ -t 1 ]]; then
    GREEN=$'\e[32m'
    YELLOW=$'\e[33m'
    RED=$'\e[31m'
    BLUE=$'\e[36m'
    RESET=$'\e[0m'
else
    GREEN=''
    YELLOW=''
    RED=''
    BLUE=''
    RESET=''
fi

log() { printf '%s[INFO]%s %s\n' "$BLUE" "$RESET" "$*"; }
ok() { printf '%s[OK]%s %s\n' "$GREEN" "$RESET" "$*"; }
warn() { printf '%s[WARN]%s %s\n' "$YELLOW" "$RESET" "$*" >&2; }
die() {
    printf '%s[ERROR]%s %s\n' "$RED" "$RESET" "$*" >&2
    exit 1
}

require_root() {
    [[ $EUID -eq 0 ]] || die 'Запусти скрипт із правами адміністратора: sudo ./setup-snapper.sh'
    command -v pacman >/dev/null 2>&1 || die 'Цей скрипт призначений для Arch Linux і pacman.'
    command -v systemctl >/dev/null 2>&1 || die 'Не знайдено systemctl.'
    command -v systemd-analyze >/dev/null 2>&1 || die 'Не знайдено systemd-analyze.'
}

check_bool() {
    [[ $2 == true || $2 == false ]] || die "$1 повинен мати значення true або false."
}

check_yes_no() {
    [[ $2 == yes || $2 == no ]] || die "$1 повинен мати значення yes або no."
}

check_nonnegative_integer() {
    [[ $2 =~ ^[0-9]+$ ]] || die "$1 має бути невід'ємним цілим числом."
}

check_limit() {
    local name=$1 value=$2 first second
    [[ $value =~ ^[0-9]+(-[0-9]+)?$ ]] || die "Некоректне значення $name: $value"
    if [[ $value == *-* ]]; then
        first=${value%-*}
        second=${value#*-}
        ((10#$first <= 10#$second)) || die "$name: початок діапазону більший за кінець."
    fi
}

validate() {
    local name config path
    local -A seen_configs=()

    for name in \
        INSTALL_PACKAGES INSTALL_SNAP_PAC INSTALL_INOTIFY_TOOLS \
        SNAPPER_WATCH_ENABLED INSTALL_GRUB_BTRFS ENABLE_GRUB_BTRFSD \
        CREATE_MISSING_CONFIGS TIMELINE_ENABLED TIMELINE_PERSISTENT \
        CLEANUP_ENABLED CLEANUP_PERSISTENT; do
        check_bool "$name" "${!name}"
    done

    [[ $ENABLE_GRUB_BTRFSD != true || $INSTALL_GRUB_BTRFS == true ]] ||
        pacman -Q grub-btrfs >/dev/null 2>&1 ||
        die 'ENABLE_GRUB_BTRFSD=true, але grub-btrfs не встановлений і INSTALL_GRUB_BTRFS=false.'

    if [[ $INSTALL_PACKAGES != true ]]; then
        if [[ $INSTALL_SNAP_PAC == true ]] && ! pacman -Qq snap-pac >/dev/null 2>&1; then
            die 'INSTALL_SNAP_PAC=true, але INSTALL_PACKAGES=false і snap-pac не встановлений.'
        fi
        if [[ $SNAPPER_WATCH_ENABLED == true ]] && ! command -v inotifywait >/dev/null 2>&1; then
            die 'SNAPPER_WATCH_ENABLED=true, але inotifywait не встановлений. Установи inotify-tools або ввімкни INSTALL_PACKAGES.'
        fi
        if [[ $INSTALL_GRUB_BTRFS == true ]] && ! pacman -Qq grub-btrfs >/dev/null 2>&1; then
            die 'INSTALL_GRUB_BTRFS=true, але INSTALL_PACKAGES=false і grub-btrfs не встановлений.'
        fi
    fi

    [[ ${#CONFIGS[@]} -gt 0 ]] || die 'Масив CONFIGS не може бути порожнім.'

    for config in "${CONFIGS[@]}"; do
        [[ $config =~ ^[a-zA-Z0-9_-]+$ ]] || die "Некоректна назва конфігурації: $config"
        [[ -z ${seen_configs[$config]:-} ]] || die "Конфігурація $config вказана повторно."
        seen_configs[$config]=1

        path=${CONFIG_PATHS[$config]:-}
        if [[ $CREATE_MISSING_CONFIGS == true ]]; then
            [[ -n $path && $path == /* ]] || die "Для $config потрібно задати абсолютний шлях у CONFIG_PATHS."
        fi
    done

    for name in \
        TIMELINE_MIN_AGE TIMELINE_LIMIT_HOURLY TIMELINE_LIMIT_DAILY \
        TIMELINE_LIMIT_WEEKLY TIMELINE_LIMIT_MONTHLY TIMELINE_LIMIT_YEARLY \
        NUMBER_MIN_AGE EMPTY_PRE_POST_MIN_AGE SNAPPER_WATCH_DEBOUNCE; do
        check_nonnegative_integer "$name" "${!name}"
    done

    check_yes_no TIMELINE_CREATE "$TIMELINE_CREATE"
    check_yes_no TIMELINE_CLEANUP "$TIMELINE_CLEANUP"
    check_yes_no NUMBER_CLEANUP "$NUMBER_CLEANUP"
    check_yes_no EMPTY_PRE_POST_CLEANUP "$EMPTY_PRE_POST_CLEANUP"

    check_limit NUMBER_LIMIT "$NUMBER_LIMIT"
    check_limit NUMBER_LIMIT_IMPORTANT "$NUMBER_LIMIT_IMPORTANT"

    [[ $TIMER_ACCURACY =~ ^[0-9]+(ms|s|min|h|d|us|ns)$ ]] ||
        die 'TIMER_ACCURACY має бути значенням на кшталт 1min, 30s або 500ms.'

    if [[ $SNAPPER_WATCH_ENABLED == true ]]; then
        ((10#$SNAPPER_WATCH_DEBOUNCE >= 1)) ||
            die 'SNAPPER_WATCH_DEBOUNCE має бути не менше 1 секунди.'
    fi

    if [[ $TIMELINE_ENABLED == true ]]; then
        systemd-analyze calendar "$TIMELINE_CALENDAR" >/dev/null ||
            die "Некоректний TIMELINE_CALENDAR: $TIMELINE_CALENDAR"
    fi

    if [[ $CLEANUP_ENABLED == true ]]; then
        systemd-analyze calendar "$CLEANUP_CALENDAR" >/dev/null ||
            die "Некоректний CLEANUP_CALENDAR: $CLEANUP_CALENDAR"
    fi
}

install_packages() {
    local -a packages=(snapper btrfs-progs)

    [[ $INSTALL_SNAP_PAC == true ]] && packages+=(snap-pac)
    [[ $INSTALL_INOTIFY_TOOLS == true || $SNAPPER_WATCH_ENABLED == true ]] &&
        packages+=(inotify-tools)
    [[ $INSTALL_GRUB_BTRFS == true ]] && packages+=(grub-btrfs)

    if [[ $INSTALL_PACKAGES == true ]]; then
        log "Встановлення потрібних пакетів: ${packages[*]}"
        pacman -S --needed -- "${packages[@]}"
    else
        log 'Встановлення пакетів вимкнено параметром INSTALL_PACKAGES.'
    fi

    command -v snapper >/dev/null 2>&1 ||
        die 'Команду snapper не знайдено. Увімкни INSTALL_PACKAGES або встанови snapper вручну.'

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
        warn 'snap-pac не встановлений: автоматичні pre/post через pacman не створюватимуться.'
        [[ $INSTALL_SNAP_PAC == true ]] ||
            log 'Скрипт не встановлює і не видаляє snap-pac за замовчуванням.'
    fi

    if [[ $SNAPPER_WATCH_ENABLED == true ]]; then
        command -v inotifywait >/dev/null 2>&1 ||
            die 'Не знайдено inotifywait. Перевір встановлення inotify-tools.'
    fi
}

ensure_config() {
    local config=$1 path=$2

    if [[ -f /etc/snapper/configs/$config ]]; then
        return 0
    fi

    if [[ $CREATE_MISSING_CONFIGS != true ]]; then
        warn "Конфігурацію $config не знайдено; її пропущено."
        return 1
    fi

    [[ -d $path ]] || die "Каталог для конфігурації $config не існує: $path"
    command -v findmnt >/dev/null 2>&1 || die 'Не знайдено findmnt.'
    command -v btrfs >/dev/null 2>&1 || die 'Не знайдено btrfs-progs.'

    [[ $(findmnt -n -o FSTYPE -T "$path") == btrfs ]] ||
        die "Шлях $path не розташований на файловій системі Btrfs."

    btrfs subvolume show "$path" >/dev/null 2>&1 ||
        die "Шлях $path не є коренем Btrfs-підтому."

    if [[ -e $path/.snapshots ]]; then
        die "Каталог $path/.snapshots уже існує, але конфігурації немає. Перевір монтування вручну; скрипт нічого не видалятиме."
    fi

    log "Створення конфігурації Snapper $config для $path."
    snapper -c "$config" create-config "$path"
}

configure_snapper() {
    local config path configured=0

    for config in "${CONFIGS[@]}"; do
        path=${CONFIG_PATHS[$config]:-}

        if ! ensure_config "$config" "$path"; then
            continue
        fi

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

    ((configured > 0)) || warn 'Жодну конфігурацію Snapper не було змінено.'
}

to_systemd_bool() {
    [[ $1 == true ]] && printf 'true' || printf 'false'
}

is_schedule_only_dropin() {
    local file=$1

    awk '
        /^[[:space:]]*([#;]|$)/ { next }

        /^[[:space:]]*\[[^]]+\][[:space:]]*$/ {
            section = $0
            gsub(/^[[:space:]]*\[/, "", section)
            gsub(/\][[:space:]]*$/, "", section)
            if (section != "Timer") has_unknown = 1
            next
        }

        {
            line = $0
            sub(/[[:space:]]*=.*/, "", line)
            key = line
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)

            if (key ~ /^(OnCalendar|OnActiveSec|OnBootSec|OnStartupSec|OnUnitActiveSec|OnUnitInactiveSec|OnClockChange|OnTimezoneChange|Persistent|AccuracySec|RandomizedDelaySec|FixedRandomDelay|WakeSystem|DeferReactivation)$/) {
                has_schedule = 1
                if (section != "Timer") has_unknown = 1
            } else {
                has_unknown = 1
            }
        }

        END {
            if (!has_schedule) exit 1
            if (has_unknown) exit 2
            exit 0
        }
    ' "$file"
}

collect_timer_dropins() {
    local unit=$1
    local dir="/etc/systemd/system/${unit}.d"
    local file status
    local -a files=()

    if [[ $unit == snapper-timeline.timer ]]; then
        TIMELINE_DROPINS_TO_REMOVE=()
    else
        CLEANUP_DROPINS_TO_REMOVE=()
    fi

    [[ -d $dir ]] || return 0

    shopt -s nullglob
    files=("$dir"/*.conf)
    shopt -u nullglob

    for file in "${files[@]}"; do
        [[ -f $file ]] || continue

        if is_schedule_only_dropin "$file"; then
            status=0
        else
            status=$?
        fi

        case $status in
            0)
                if [[ $unit == snapper-timeline.timer ]]; then
                    TIMELINE_DROPINS_TO_REMOVE+=("$file")
                else
                    CLEANUP_DROPINS_TO_REMOVE+=("$file")
                fi
                ;;
            1)
                ;;
            2)
                die "Drop-in $file містить разом розклад та інші налаштування. Автоматично його змінювати небезпечно; розділи налаштування вручну."
                ;;
            *)
                die "Не вдалося перевірити drop-in: $file"
                ;;
        esac
    done
}

write_timer_override() {
    local unit=$1 calendar=$2 persistent=$3
    local dir="/etc/systemd/system/${unit}.d"
    local file="${dir}/zz-setup-snapper-weekly.conf"
    local marker='# Єдиний розклад, керований setup-snapper.sh.'
    local temp

    [[ -f /usr/lib/systemd/system/$unit || -f /etc/systemd/system/$unit ]] ||
        die "Не знайдено systemd unit: $unit"

    install -d -m 0755 -- "$dir"

    if [[ -e $file ]]; then
        die "Цільовий файл $file уже існує та не був визначений як безпечний schedule-only drop-in."
    fi

    temp=$(mktemp "${dir}/.zz-setup-snapper.XXXXXX")

    cat >"$temp" <<EOF_TIMER
$marker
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
    mv -f -- "$temp" "$file"
    ok "Створено єдиний розклад $unit: $calendar."
}

configure_timers() {
    local file

    collect_timer_dropins snapper-timeline.timer
    collect_timer_dropins snapper-cleanup.timer

    local timeline_target='/etc/systemd/system/snapper-timeline.timer.d/zz-setup-snapper-weekly.conf'
    local cleanup_target='/etc/systemd/system/snapper-cleanup.timer.d/zz-setup-snapper-weekly.conf'

    if [[ -e $timeline_target ]] && [[ ! " ${TIMELINE_DROPINS_TO_REMOVE[*]} " == *" $timeline_target "* ]]; then
        die "Цільовий файл $timeline_target існує та не є старим schedule-only drop-in."
    fi
    if [[ -e $cleanup_target ]] && [[ ! " ${CLEANUP_DROPINS_TO_REMOVE[*]} " == *" $cleanup_target "* ]]; then
        die "Цільовий файл $cleanup_target існує та не є старим schedule-only drop-in."
    fi

    for file in "${TIMELINE_DROPINS_TO_REMOVE[@]}"; do
        log "Видалення старого schedule-only drop-in: $file"
        rm -- "$file"
    done

    for file in "${CLEANUP_DROPINS_TO_REMOVE[@]}"; do
        log "Видалення старого schedule-only drop-in: $file"
        rm -- "$file"
    done

    write_timer_override snapper-timeline.timer \
        "$TIMELINE_CALENDAR" "$(to_systemd_bool "$TIMELINE_PERSISTENT")"

    write_timer_override snapper-cleanup.timer \
        "$CLEANUP_CALENDAR" "$(to_systemd_bool "$CLEANUP_PERSISTENT")"

    systemctl daemon-reload

    if [[ $TIMELINE_ENABLED == true ]]; then
        systemctl enable snapper-timeline.timer
        systemctl restart snapper-timeline.timer
        ok 'Таймер timeline увімкнено та перезапущено з єдиним розкладом.'
    else
        systemctl disable --now snapper-timeline.timer
        warn 'Таймер timeline вимкнено відповідно до налаштувань.'
    fi

    if [[ $CLEANUP_ENABLED == true ]]; then
        systemctl enable snapper-cleanup.timer
        systemctl restart snapper-cleanup.timer
        ok 'Таймер cleanup увімкнено та перезапущено з єдиним розкладом.'
    else
        systemctl disable --now snapper-cleanup.timer
        warn 'Таймер cleanup вимкнено відповідно до налаштувань.'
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
# Snapper watcher
# ============================================================

file_has_managed_marker() {
    local file=$1 current_marker=$2 legacy_marker=$3

    grep -qF -- "$current_marker" "$file" ||
        grep -qF -- "$legacy_marker" "$file"
}

configure_snapper_watch() {
    local unit_file='/etc/systemd/system/snapper-watch.service'
    local script_file='/usr/local/libexec/snapper-watch.sh'

    local unit_marker='# Керування snapper-watch.service: setup-snapper.sh.'
    local script_marker='# Керування snapper-watch helper: setup-snapper.sh.'

    local legacy_unit_marker='# Керування snapper-watch.service: setup-snapper-weekly.sh.'
    local legacy_script_marker='# Керування snapper-watch helper: setup-snapper-weekly.sh.'

    local config path snapshots_dir temp
    local -a watch_paths=()

    if [[ $SNAPPER_WATCH_ENABLED != true ]]; then
        if [[ -f $unit_file ]] &&
            file_has_managed_marker "$unit_file" "$unit_marker" "$legacy_unit_marker"; then
            systemctl disable --now snapper-watch.service
            ok 'snapper-watch.service вимкнено; файли залишено для повторного ввімкнення.'
        else
            log 'snapper-watch вимкнено в налаштуваннях; сторонню службу не змінюємо.'
        fi
        return 0
    fi

    command -v inotifywait >/dev/null 2>&1 ||
        die 'Для snapper-watch потрібен inotify-tools.'

    for config in "${CONFIGS[@]}"; do
        [[ -f /etc/snapper/configs/$config ]] || continue
        path=${CONFIG_PATHS[$config]:-}

        [[ -n $path ]] || {
            warn "Для $config не задано CONFIG_PATHS; каталог не додано до snapper-watch."
            continue
        }

        if [[ $path == '/' ]]; then
            snapshots_dir='/.snapshots'
        else
            snapshots_dir="${path%/}/.snapshots"
        fi

        if [[ -d $snapshots_dir ]]; then
            watch_paths+=("$snapshots_dir")
        else
            warn "Каталог $snapshots_dir не знайдено; його пропущено для snapper-watch."
        fi
    done

    ((${#watch_paths[@]} > 0)) ||
        die 'SNAPPER_WATCH_ENABLED=true, але не знайдено жодного доступного каталогу .snapshots.'

    if [[ -e $unit_file ]] &&
        ! file_has_managed_marker "$unit_file" "$unit_marker" "$legacy_unit_marker"; then
        die "$unit_file уже існує та не належить цьому скрипту. Сторонній файл не змінено."
    fi

    if [[ -e $script_file ]] &&
        ! file_has_managed_marker "$script_file" "$script_marker" "$legacy_script_marker"; then
        die "$script_file уже існує та не належить цьому скрипту. Сторонній файл не змінено."
    fi

    install -d -m 0755 /usr/local/libexec

    temp=$(mktemp /usr/local/libexec/.snapper-watch.XXXXXX)

    {
        printf '%s\n' '#!/usr/bin/env bash' "$script_marker" 'set -Eeuo pipefail' ''
        printf 'WATCH_PATHS=('
        printf ' %q' "${watch_paths[@]}"
        printf ' )\n'

        cat <<'WATCH_SCRIPT'

# Перевіряємо тип знімка за метаданими Snapper.
is_post_snapshot() {
    local info_file=$1

    [[ -f $info_file ]] || return 1
    grep -Eq '<type>[[:space:]]*post[[:space:]]*</type>' "$info_file"
}

# Очікуємо завершення запису info.xml.
# Перевіряємо стабільність розміру та часу зміни файлу.
# Це дозволяє не читати метадані посеред запису.
wait_for_info_xml() {
    local info_file=$1
    local previous=''
    local current=''
    local attempt

    for ((attempt = 0; attempt < 1200; attempt++)); do
        if [[ -f $info_file ]]; then
            current=$(stat -c '%s:%y' -- "$info_file" 2>/dev/null || true)

            if [[ -n $current && $current == "$previous" ]]; then
                return 0
            fi

            previous=$current
        else
            previous=''
        fi

        sleep 0.1
    done

    printf '[snapper-watch] Час очікування info.xml вичерпано: %s\n' \
        "$info_file" >&2
    return 1
}

# Перевіряємо новий каталог знімка.
# Snapper використовує числові назви каталогів.
process_snapshot_dir() {
    local snapshot_dir=$1
    local snapshot_name=${snapshot_dir##*/}
    local info_file="${snapshot_dir}/info.xml"

    [[ $snapshot_name =~ ^[0-9]+$ ]] || return 1
    [[ -d $snapshot_dir ]] || return 1

    if ! wait_for_info_xml "$info_file"; then
        return 1
    fi

    is_post_snapshot "$info_file" || return 1

    printf '[snapper-watch] Виявлено post-знімок: %s\n' "$snapshot_dir"
    return 0
}

# Запускаємо cleanup. systemctl start очікує завершення job systemd.
run_cleanup() {
    printf '[snapper-watch] Період тиші завершено. Запускаю cleanup.\n'

    if systemctl start snapper-cleanup.service; then
        printf '[snapper-watch] snapper-cleanup.service успішно завершився.\n'
    else
        local status=$?
        printf '[snapper-watch] Помилка запуску snapper-cleanup.service (код %s).\n' "$status" >&2
        return "$status"
    fi
}

# ВАЖЛИВО:
# Спостерігаємо тільки за верхнім рівнем .snapshots.
# Не використовуємо --recursive, оскільки він обходить snapshot/
# усередині кожного знімка та створює величезну кількість inotify watches.
#
# Події CREATE та MOVED_TO потрібні для виявлення нових каталогів.
# Вміст snapshot/ не відстежується.
#
# Після виявлення каталогу перевіряємо його info.xml.
# Debounce читає той самий потік подій через read -t, не блокуючи
# отримання наступних подій на час очікування.
set -o pipefail

if inotifywait \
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

        debounce=${SNAPPER_WATCH_DEBOUNCE:-60}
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

                # read повертає код понад 128 при завершенні timeout.
                if ((read_status > 128)); then
                    break
                fi

                # EOF означає, що inotifywait завершився.
                printf '[snapper-watch] Потік inotifywait завершився неочікувано.\n' >&2
                exit 1
            fi
        done

        run_cleanup
    done
then
    printf '[snapper-watch] Потік inotifywait завершився неочікувано.\n' >&2
    exit 1
else
    status=$?
    printf '[snapper-watch] inotifywait завершився з помилкою (код %s).\n' "$status" >&2
    exit "$status"
fi
WATCH_SCRIPT
    } >"$temp"

    chmod 0755 "$temp"
    install -m 0755 "$temp" "$script_file"
    rm -f -- "$temp"

    temp=$(mktemp /etc/systemd/system/.snapper-watch.XXXXXX)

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
    install -m 0644 "$temp" "$unit_file"
    rm -f -- "$temp"

    systemctl daemon-reload

    systemctl enable snapper-watch.service
    systemctl restart snapper-watch.service

    ok "snapper-watch.service перезапущено; відстежуються: ${watch_paths[*]}"
    log "Post-події об'єднуються; cleanup запускається після ${SNAPPER_WATCH_DEBOUNCE} с тиші."
}

show_status() {
    local hook

    printf '\n'
    log 'Поточний стан таймерів Snapper:'
    systemctl list-timers --all \
        snapper-timeline.timer snapper-cleanup.timer --no-pager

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

parse_arguments() {
    case ${1:-} in
        '') ;;
        --dry-run)
            DRY_RUN=true
            ;;
        --help | -h)
            cat <<'HELP'
Використання: sudo ./setup-snapper.sh [--dry-run]

  --dry-run   Перевірити параметри та показати план без змін у системі.
  --help      Показати цю довідку.
HELP
            exit 0
            ;;
        *)
            die "Невідомий аргумент: $1. Використай --help."
            ;;
    esac

    (($# <= 1)) || die 'Дозволено лише один аргумент: --dry-run або --help.'
}

show_dry_run_plan() {
    local file
    local -a packages=(snapper btrfs-progs)

    [[ $INSTALL_SNAP_PAC == true ]] && packages+=(snap-pac)
    [[ $INSTALL_INOTIFY_TOOLS == true || $SNAPPER_WATCH_ENABLED == true ]] &&
        packages+=(inotify-tools)
    [[ $INSTALL_GRUB_BTRFS == true ]] && packages+=(grub-btrfs)

    collect_timer_dropins snapper-timeline.timer
    collect_timer_dropins snapper-cleanup.timer

    printf '\n'
    log 'DRY-RUN: режим перевірки — жодних змін у системі не буде.'
    log "Пакети, які були б перевірені/встановлені: ${packages[*]}"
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
        printf '  Старих schedule-only файлів немає.\n'
    fi

    printf '  [СТВОРИТИ] /etc/systemd/system/snapper-timeline.timer.d/zz-setup-snapper-weekly.conf\n'

    printf '\n'
    log 'Drop-in-файли cleanup:'

    if ((${#CLEANUP_DROPINS_TO_REMOVE[@]})); then
        for file in "${CLEANUP_DROPINS_TO_REMOVE[@]}"; do
            printf '  [ВИДАЛИТИ] %s\n' "$file"
        done
    else
        printf '  Старих schedule-only файлів немає.\n'
    fi

    printf '  [СТВОРИТИ] /etc/systemd/system/snapper-cleanup.timer.d/zz-setup-snapper-weekly.conf\n'

    printf '\n'

    if [[ $SNAPPER_WATCH_ENABLED == true ]]; then
        log 'Файли snapper-watch:'
        printf '  [СТВОРИТИ/ОНОВИТИ] /usr/local/libexec/snapper-watch.sh\n'
        printf '  [СТВОРИТИ/ОНОВИТИ] /etc/systemd/system/snapper-watch.service\n'
        log "Watcher відстежуватиме лише верхній рівень .snapshots."
        log "Post-події об'єднуватимуться; cleanup запускатиметься після ${SNAPPER_WATCH_DEBOUNCE}s тиші."
        log 'Активна служба буде перезапущена після оновлення файлів.'
    else
        log 'snapper-watch вимкнено; буде вимкнено лише службу з маркером цього скрипту.'
    fi

    log 'Сторонні drop-in-файли без параметрів розкладу залишаться без змін.'
    log 'Змішані drop-in-файли блокують застосування для безпеки.'
    log 'Політики Snapper були б застосовані до вказаних конфігурацій.'
    ok 'DRY-RUN завершено: файли, пакети, конфігурації та служби не змінювалися.'
}

main() {
    parse_arguments "$@"
    require_root
    validate

    if [[ $DRY_RUN == true ]]; then
        show_dry_run_plan
        return 0
    fi

    install_packages
    configure_snapper
    configure_timers
    configure_snapper_watch
    show_status

    ok 'Налаштування Snapper завершено.'
    ok 'snap-pac не видалявся; його hooks не змінювалися.'
    ok 'Резервні копії конфігурацій не створювалися.'
    ok 'Команди прямого видалення знімків не виконувалися.'
    log 'Надалі cleanup видалятиме лише знімки, що підпадають під налаштовані політики Snapper.'

    if [[ $SNAPPER_WATCH_ENABLED == true ]]; then
        ok 'snapper-watch.service налаштовано та перезапущено.'
    else
        ok 'snapper-watch вимкнено; сторонні служби не змінювалися.'
    fi
}

main "$@"

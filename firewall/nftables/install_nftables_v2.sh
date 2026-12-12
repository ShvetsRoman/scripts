#!/usr/bin/env bash
# ============================================================
# Налаштування nftables (+ опційно Fail2ban) для Arch Linux
# Використання:
#   ./install_nftables_v2.sh                      # запитає про Fail2ban інтерактивно
#   ./install_nftables_v2.sh --ssh-port 2240 --fail2ban
#   ./install_nftables_v2.sh --ssh-port 22,2240 --no-fail2ban
#   ./install_nftables_v2.sh --no-fail2ban --yes  # без інтерактивних питань
#   (якщо sshd не запущений — вкажіть --ssh-port, інакше знадобиться --force)
#
# Замінюється лише власна таблиця `inet filter` (destroy table), тому
# сторонні таблиці (Docker, libvirt, tailscale, f2b) не зачіпаються.
# Увага: `forward` має policy drop — forward-трафік контейнерів/VM/VPN
# потрібно дозволяти окремо; скрипт лише попереджає про активні служби.
# ============================================================

set -Eeuo pipefail
umask 022
# Фіксований PATH: захист від підміни команд через успадкований PATH
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

CONF_NFT="/etc/nftables.conf"
# Drop-in, а не jail.local: не перезаписуємо чужі jails/override'и
# 'zz-' сортується після будь-яких jail.d/*.conf (fail2ban читає їх за алфавітом)
JAIL_DROPIN="/etc/fail2ban/jail.d/zz-nftables-ssh.conf"

# Кольори для виводу
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Функції логування ($* — усі аргументи; log_error завершує скрипт)
log_info()    { echo -e "${BLUE}[INFO]${NC} $*"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $*"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $*"; }
log_error()   { echo -e "${RED}[ERROR]${NC} $*" >&2; exit 1; }

# ---------- Стан ----------
SSH_PORTS_ARG=""
WITH_F2B=""
ASSUME_YES="no"
FORCE="no"

declare -a PORTS=()
declare -a TMP_FILES=()
LAST_BACKUP=""
LIVE_TABLE_BACKUP=""
PORTS_FALLBACK="no"
NFT_WAS_ENABLED=""

cleanup() {
    local f
    for f in ${TMP_FILES[@]+"${TMP_FILES[@]}"}; do
        [[ -e "$f" ]] && rm -f -- "$f"
    done
    return 0
}
trap cleanup EXIT

# ---------- Аргументи ----------
usage() {
    cat <<USAGE
Використання: $0 [ options ]
  --ssh-port PORT[,PORT...]  Порт(и) SSH для правила nftables / fail2ban
                             (за замовчуванням визначається автоматично)
  --fail2ban                 Встановити та налаштувати Fail2ban
  --no-fail2ban              Пропустити Fail2ban
  -y, --yes                  Не ставити інтерактивних питань (Fail2ban тощо);
                             не обходить ризик lockout/forward (для цього --force)
      --force                Дозволити застосування при ризику lockout:
                             порт SSH не визначено або він поза списком
  -h, --help                 Ця довідка
USAGE
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --ssh-port)
                [[ $# -ge 2 ]] || { usage >&2; log_error "--ssh-port потребує аргументу"; }
                [[ -n "$2" ]] || log_error "--ssh-port: порожнє значення"
                SSH_PORTS_ARG+="${SSH_PORTS_ARG:+,}$2"
                shift 2
                ;;
            --fail2ban)    WITH_F2B="yes"; shift ;;
            --no-fail2ban) WITH_F2B="no"; shift ;;
            -y|--yes)      ASSUME_YES="yes"; shift ;;
            --force)       FORCE="yes"; shift ;;
            -h|--help)     usage; exit 0 ;;
            *)             usage >&2; log_error "Невідомий аргумент: $1" ;;
        esac
    done
}

# ---------- Порти ----------
# Додає порти зі списку, розділеного комами/пробілами, у глобальний масив PORTS.
parse_ports() {
    local raw="$1" item num
    local -a items=()
    [[ -n "$raw" ]] || log_error "--ssh-port: порожнє значення"
    [[ "$raw" != *$'\n'* ]] || log_error "--ssh-port: багаторядкове значення не підтримується"
    IFS=', ' read -r -a items <<< "$raw"
    for item in "${items[@]}"; do
        [[ -z "$item" ]] && continue
        [[ "$item" =~ ^[0-9]{1,5}$ ]] || log_error "--ssh-port: '$item' не є числом"
        # 10# — щоб провідні нулі (08, 022) не трактувалися як вісімкові
        num=$((10#$item))
        (( num >= 1 && num <= 65535 )) || log_error "--ssh-port: $item поза діапазоном 1-65535"
        PORTS+=("$num")
    done
    (( ${#PORTS[@]} > 0 )) || log_error "--ssh-port: не вказано жодного порту"
    mapfile -t PORTS < <(printf '%s\n' "${PORTS[@]}" | sort -nu)
}

# Заповнює PORTS з багаторядкового списку (результати визначення).
fill_ports() {
    local list="$1" p num
    while IFS= read -r p; do
        [[ -z "$p" ]] && continue
        [[ "$p" =~ ^[0-9]{1,5}$ ]] || continue
        num=$((10#$p))
        (( num >= 1 && num <= 65535 )) || continue
        PORTS+=("$num")
    done <<< "$list"
    if (( ${#PORTS[@]} )); then
        mapfile -t PORTS < <(printf '%s\n' "${PORTS[@]}" | sort -nu)
    fi
}

# Усі слухані TCP-порти (без прив'язки до процесу).
listening_tcp_ports() {
    ss -H -tln 2>/dev/null \
        | awk '{print $4}' \
        | sed -nE 's/.*:([0-9]+)$/\1/p' \
        | sort -nu || true
}

# Фактично слухані sshd порти (якщо sshd запущений).
listening_ssh_ports() {
    pidof sshd >/dev/null 2>&1 || return 0
    ss -H -tlnp 2>/dev/null \
        | awk '/sshd/ {print $4}' \
        | sed -nE 's/.*:([0-9]+)$/\1/p' \
        | sort -nu || true
}

# Порти з конфігів sshd. Drop-in файли читаються першими: в Arch
# `Include /etc/ssh/sshd_config.d/*.conf` стоїть на початку sshd_config.
# Директива Port може повторюватися (sshd слухає всі вказані порти).
config_ssh_ports() {
    local -a files=()
    local effective=""

    # Найнадійніше: ефективний конфіг sshd (враховує Include, Match тощо)
    if command -v sshd >/dev/null 2>&1 && effective=$(sshd -T 2>/dev/null) && [[ -n "$effective" ]]; then
        awk '$1 == "port" {print $2}' <<< "$effective" | sort -nu
        return 0
    fi

    shopt -s nullglob
    files=(/etc/ssh/sshd_config.d/*.conf)
    shopt -u nullglob

    {
        if (( ${#files[@]} )); then
            cat -- "${files[@]}" 2>/dev/null || true
        fi
        cat /etc/ssh/sshd_config 2>/dev/null || true
    } | sed -nE 's/^[[:space:]]*[Pp][Oo][Rr][Tt][[:space:]=]+([0-9]+).*$/\1/p' | sort -nu || true
}

# Пріоритет: CLI > об'єднання (фактично слухані ∪ ефективний конфіг sshd) > 22.
detect_ports() {
    local listening configured

    if (( ${#PORTS[@]} == 0 )) && [[ -n "$SSH_PORTS_ARG" ]]; then
        parse_ports "$SSH_PORTS_ARG"
    fi
    if (( ${#PORTS[@]} )); then
        return 0
    fi

    listening=$(listening_ssh_ports || true)
    configured=$(config_ssh_ports || true)

    if [[ -n "$listening" && -n "$configured" ]]; then
        if [[ "$(tr '\n' ',' <<< "$listening")" != "$(tr '\n' ',' <<< "$configured")" ]]; then
            log_warning "sshd слухає ${listening//$'\n'/,}, а конфіг вказує ${configured//$'\n'/,}. Використовую об'єднання."
        fi
        fill_ports "$listening"
        fill_ports "$configured"
    elif [[ -n "$listening" ]]; then
        fill_ports "$listening"
    elif [[ -n "$configured" ]]; then
        fill_ports "$configured"
    else
        PORTS=(22)
        PORTS_FALLBACK="yes"
        log_warning "Не вдалося визначити SSH-порт — використовую 22"
    fi
}

is_port_allowed() {
    local p="$1" x
    for x in "${PORTS[@]}"; do
        [[ "$x" == "$p" ]] && return 0
    done
    return 1
}

# Перевірка перед застосуванням: чи не втратимо доступ.
confirm_ports() {
    local p listening configured="" need_confirm=0

    if pidof sshd >/dev/null 2>&1; then
        # Спершу порти саме sshd; якщо не зіставились — усі TCP-листенерів
        listening=$(listening_ssh_ports)
        [[ -z "$listening" ]] && listening=$(listening_tcp_ports)
        configured=$(config_ssh_ports || true)
        for p in "${PORTS[@]}"; do
            # Порт з ефективного конфігу sshd — очікуваний, навіть якщо ще не слухається
            grep -qx "$p" <<< "$configured" && continue
            if ! grep -qx "$p" <<< "$listening"; then
                log_warning "SSH-порт $p зараз НЕ слухається sshd"
                need_confirm=1
            fi
        done
    elif [[ -n "$SSH_PORTS_ARG" ]]; then
        log_info "sshd не запущений — використовую явно вказані порти ${PORTS[*]}"
    else
        log_warning "sshd не запущений, а порт(и) не вказано явно — потрібне підтвердження"
        need_confirm=1
    fi

    # Під sudo SSH_CONNECTION зазвичай відсутній — тоді перевірка спирається
    # на фактично слухані порти sshd (sshd -T / ss)
    if [[ -n "${SSH_CONNECTION:-}" ]]; then
        local current_port
        current_port=$(awk '{print $4}' <<< "$SSH_CONNECTION")
        if ! is_port_allowed "$current_port"; then
            log_warning "Поточне SSH-з'єднання йде через порт $current_port, якого немає в правилах (${PORTS[*]})"
            need_confirm=1
        fi
    fi

    if (( need_confirm )); then
        # --yes не обходить ризик lockout; це робить лише --force
        if [[ "$FORCE" == "yes" ]]; then
            if [[ "$PORTS_FALLBACK" == "yes" && -z "$SSH_PORTS_ARG" ]]; then
                log_error "--force без визначеного порту небезпечний: вкажіть --ssh-port"
            fi
            log_warning "Продовжую попри ризик lockout (--force)"
            return 0
        fi
        if [[ ! -t 0 ]]; then
            log_error "Небезпечний SSH-порт: потрібен інтерактивний термінал або --force"
        fi
        local ans=""
        read -r -p "Все одно продовжити? [y/N] " ans || ans=""
        [[ "$ans" =~ ^[Yy]$ ]] || log_error "Скасовано користувачем"
    fi
}

# ---------- Допоміжні функції ----------
# Бекап файлу; шлях до копії — у LAST_BACKUP.
backup_file() {
    LAST_BACKUP=""
    [[ -e "$1" ]] || return 0
    local ts dest
    ts=$(date +%Y%m%d-%H%M%S)
    dest="${1}.bak.${ts}"
    # Унікальність у межах однієї секунди
    [[ -e "$dest" ]] && dest="${dest}.$$"
    # -L: копіюємо вміст, навіть якщо цільовий файл — symlink
    cp -L -p -- "$1" "$dest" || log_error "Не вдалося створити бекап $1"
    LAST_BACKUP="$dest"
    log_info "Бекап: $dest"
}

# Знімок поточної таблиці inet filter для відкату в ядрі.
save_live_table() {
    LIVE_TABLE_BACKUP=""
    command -v nft >/dev/null 2>&1 || return 0
    nft list table inet filter >/dev/null 2>&1 || return 0
    local tmp
    tmp=$(mktemp /tmp/nft-filter.XXXXXX)
    TMP_FILES+=("$tmp")
    if nft list table inet filter > "$tmp" 2>/dev/null; then
        LIVE_TABLE_BACKUP="$tmp"
    else
        rm -f -- "$tmp"
    fi
}

# Атомарний запис файлу: вміст читається зі stdin.
write_atomic() {
    local dest="$1" mode="$2" tmp
    tmp=$(mktemp "${dest}.XXXXXX")
    TMP_FILES+=("$tmp")
    cat > "$tmp"
    chmod "$mode" "$tmp"
    chown root:root "$tmp" 2>/dev/null || true
    # mv у тому ж каталозі — атомарна заміна (rename), без часткового запису
    mv -f -- "$tmp" "$dest"
}

# Повертає попередній файл конфігурації з бекапу (атомарно).
restore_config() {
    local backup="$1"
    if [[ -n "$backup" && -f "$backup" ]]; then
        write_atomic "$CONF_NFT" 0644 < "$backup"
        log_warning "Файл ${CONF_NFT} відновлено з ${backup}"
    else
        rm -f -- "$CONF_NFT"
        log_warning "Попереднього ${CONF_NFT} не було — створений файл видалено"
    fi
}

# Повертає попередній ruleset у ядро: спершу знімок живої таблиці,
# інакше — попередній файл конфігурації. Валідація — до destroy.
restore_ruleset() {
    local backup="$1"

    if [[ -n "$LIVE_TABLE_BACKUP" && -s "$LIVE_TABLE_BACKUP" ]] \
        && nft -c -f "$LIVE_TABLE_BACKUP" 2>/dev/null; then
        nft destroy table inet filter 2>/dev/null || true
        if nft -f "$LIVE_TABLE_BACKUP" 2>/dev/null; then
            log_warning "Попередню таблицю inet filter відновлено з ${LIVE_TABLE_BACKUP}"
            if [[ -z "$backup" ]]; then
                log_warning "Файлу ${CONF_NFT} не було — живий ruleset не відновиться після ребуту"
            fi
            return 0
        fi
        log_warning "Не вдалося відновити таблицю з ${LIVE_TABLE_BACKUP}"
    fi

    if [[ -n "$backup" && -f "$backup" ]]; then
        if ! nft -c -f "$backup" 2>/dev/null; then
            log_warning "Бекап ${backup} не проходить nft -c — не застосовую його"
        else
            nft destroy table inet filter 2>/dev/null || true
            if nft -f "$backup" 2>/dev/null; then
                log_warning "Попередній ruleset відновлено з ${backup}"
                # Старий файл може містити flush ruleset — повертаємо таблицю f2b
                if systemctl is-active --quiet fail2ban 2>/dev/null; then
                    systemctl restart fail2ban >/dev/null 2>&1 \
                        || log_warning "fail2ban не перезапустився після відкату"
                fi
                return 0
            fi
            log_warning "Не вдалося відновити ruleset з ${backup}"
        fi
    fi

    # Відновити не вдалося — прибираємо частково застосовану таблицю
    nft destroy table inet filter 2>/dev/null || true
    if [[ -n "$backup" && -f "$backup" ]]; then
        log_warning "Бекап ${backup} не застосовано — таблицю inet filter видалено (правил немає)"
    else
        log_warning "Попереднього ruleset не було — таблицю inet filter видалено (правил немає)"
    fi
    return 0
}

# Після невдалого apply на чистій системі вимикаємо юніт, який ми увімкнули.
rollback_service_state() {
    if [[ "${NFT_WAS_ENABLED:-}" == "no" ]]; then
        if systemctl disable nftables >/dev/null 2>&1; then
            log_warning "nftables.service вимкнено (до запуску він був вимкнений)"
        fi
    fi
}

# Очікування юніту systemd (для fail2ban; nftables — oneshot без RemainAfterExit).
wait_for_unit() {
    local unit="$1" i
    for (( i = 0; i < 15; i++ )); do
        systemctl is-active --quiet "$unit" && return 0
        sleep 1
    done
    return 1
}

# Перевірка, що правила справді в ядрі.
verify_applied() {
    local rules
    rules=$(nft list chain inet filter input 2>/dev/null) || return 1
    grep -q 'policy drop' <<< "$rules" && grep -q 'comment "SSH"' <<< "$rules"
}

# Перевірка, що всі реально слухані порти sshd дозволені.
verify_listening_ports() {
    local p found=0
    if pidof sshd >/dev/null 2>&1; then
        while IFS= read -r p; do
            [[ -z "$p" ]] && continue
            found=1
            is_port_allowed "$p" || return 1
        done < <(listening_ssh_ports)
        # sshd працює, але жодного його слухача не зіставлено.
        # Для socket-activation listener належить systemd — це не помилка.
        if (( !found )); then
            systemctl is-active --quiet sshd.socket 2>/dev/null && return 0
            return 1
        fi
    fi
    if [[ -n "${SSH_CONNECTION:-}" ]]; then
        is_port_allowed "$(awk '{print $4}' <<< "$SSH_CONNECTION")" || return 1
    fi
    return 0
}

# Формат для nft: 2240 або { 22, 2240 }.
ports_nft() {
    if (( $# == 1 )); then
        printf '%s' "$1"
    else
        local IFS=', '
        printf '{ %s }' "$*"
    fi
}

# Формат для jail.local (fail2ban приймає список через кому).
ports_f2b() {
    local IFS=','
    printf '%s' "$*"
}

# Повертає 1, якщо є активні споживачі forward-трафіку.
warn_forward_consumers() {
    local svc found=0
    for svc in docker libvirtd virtqemud podman tailscaled; do
        if systemctl is-active --quiet "$svc" 2>/dev/null; then
            log_warning "Служба '${svc}' активна: forward policy drop може заблокувати трафік контейнерів/VM/VPN"
            found=1
        fi
    done
    (( found )) && return 1
    return 0
}

# ============================================================
# nftables
# ============================================================
setup_nftables() {
    log_info "Налаштування nftables..."

    if ! command -v nft >/dev/null 2>&1; then
        log_info "nft не знайдено. Встановлення nftables..."
        pacman -S --noconfirm --needed nftables || log_error "Не вдалося встановити nftables"
    fi
    log_success "nftables доступний"

    local previous_conf=""
    save_live_table
    backup_file "$CONF_NFT"
    previous_conf="$LAST_BACKUP"

    local PORTS_NFT
    PORTS_NFT=$(ports_nft "${PORTS[@]}")

    write_atomic "$CONF_NFT" 0644 <<EOF
# Керований файл: install_nftables_v2.sh
# Замінюється лише таблиця inet filter; сторонні таблиці не зачіпаються.
# SSH-порти: ${PORTS[*]}

destroy table inet filter

table inet filter {

    chain input {
        type filter hook input priority filter; policy drop;

        # Уже встановлені та пов'язані з'єднання
        ct state established,related counter accept

        # Некоректні пакети
        ct state invalid counter drop

        # Loopback
        iifname "lo" counter accept

        # ICMPv6: NDP і повідомлення про помилки (без packet-too-big ламається PMTU)
        icmpv6 type { destination-unreachable, packet-too-big, time-exceeded, parameter-problem, nd-neighbor-solicit, nd-neighbor-advert, nd-router-advert, nd-router-solicit } counter accept
        limit rate 10/second icmpv6 type echo-request counter accept

        # ICMPv4: помилки та ping з обмеженням швидкості (анти-flood)
        icmp type { destination-unreachable, time-exceeded, parameter-problem } counter accept
        limit rate 10/second icmp type echo-request counter accept

        # DHCP / DHCPv6 клієнт — інакше після оренди можна втратити мережу
        udp sport 67 udp dport 68 counter accept
        udp sport 547 udp dport 546 counter accept

        # SSH (порт відкрито на всіх інтерфейсах; для ListenAddress-обмежень
        # додайте, наприклад: ip saddr 192.168.1.0/24 tcp dport ...)
        tcp dport ${PORTS_NFT} ct state new counter accept comment "SSH"

        # HTTP / HTTPS
        # tcp dport { 80, 443 } ct state new counter accept

        # Логування лише відхилених пакетів (з лімітом); далі діє policy drop
        limit rate 5/second burst 10 packets counter log prefix "nftables-drop: " level warn
    }

    chain forward {
        type filter hook forward priority filter; policy drop;
    }

    chain output {
        type filter hook output priority filter; policy accept;
    }
}
EOF

    # Спочатку перевірка синтаксису — щоб не залишити машину без правил
    if ! nft -c -f "$CONF_NFT"; then
        restore_config "$previous_conf"
        log_error "Синтаксична помилка в ${CONF_NFT}"
    fi

    # Юніт nftables — oneshot без RemainAfterExit, тому is-active не працює.
    if systemctl is-enabled --quiet nftables 2>/dev/null; then
        NFT_WAS_ENABLED="yes"
    else
        NFT_WAS_ENABLED="no"
    fi
    if ! systemctl enable nftables >/dev/null 2>&1; then
        restore_config "$previous_conf"
        log_error "Не вдалося увімкнути nftables.service — конфіг відкочено"
    fi
    if ! systemctl restart nftables; then
        restore_config "$previous_conf"
        restore_ruleset "$previous_conf"
        rollback_service_state "$previous_conf"
        log_error "nftables.service не зміг застосувати ${CONF_NFT}"
    fi

    if ! verify_applied; then
        restore_config "$previous_conf"
        restore_ruleset "$previous_conf"
        rollback_service_state "$previous_conf"
        log_error "Правила inet filter input не знайдено після застосування"
    fi

    if ! verify_listening_ports; then
        if [[ "$FORCE" == "yes" ]]; then
            log_warning "sshd слухає порт поза списком ${PORTS[*]}, але --force — залишаю правила"
        else
            restore_config "$previous_conf"
            restore_ruleset "$previous_conf"
            rollback_service_state "$previous_conf"
            log_error "sshd слухає порт, якого немає в правилах — зміни відкочено"
        fi
    fi

    log_success "nftables налаштовано (SSH: ${PORTS[*]})"
}

# ============================================================
# Fail2ban (опційно)
# ============================================================
setup_fail2ban() {
    log_info "Налаштування Fail2ban..."

    if ! command -v fail2ban-client >/dev/null 2>&1; then
        log_info "fail2ban не знайдено. Встановлення fail2ban..."
        pacman -S --noconfirm --needed fail2ban || log_error "Не вдалося встановити fail2ban"
    fi
    log_success "Fail2ban доступний"

    if [[ -f /etc/fail2ban/jail.local ]]; then
        log_warning "Існуючий /etc/fail2ban/jail.local не змінюється, але має вищий пріоритет за drop-in"
    fi

    mkdir -p /etc/fail2ban/jail.d
    backup_file "$JAIL_DROPIN"
    local previous_jail="$LAST_BACKUP"

    local PORTS_F2B
    PORTS_F2B=$(ports_f2b "${PORTS[@]}")

    # Примітка: drop-in з After=nftables.service не потрібен — в Arch
    # fail2ban.service уже містить After= і PartOf=nftables.service.
    # Тому restart nftables автоматично перезапускає fail2ban і повертає бани.
    # Пишемо окремий drop-in (zz-), щоб:
    #  - не затирати інші jails у jail.local;
    #  - мати пріоритет над jail.d/*.conf (алфавітний порядок читання).
    # Усі параметри — лише в [sshd], без глобального [DEFAULT].
    write_atomic "$JAIL_DROPIN" 0644 <<EOF
[sshd]
enabled = true
# Той самий набір портів, що й у nftables.conf
port = ${PORTS_F2B}
# Початковий час блокування IP
bantime = 1h
# Період, протягом якого рахуються невдалі спроби
findtime = 10m
# Кількість невдалих спроб до блокування
maxretry = 3
# Поступове збільшення часу блокування
bantime.increment = true
bantime.factor = 2
bantime.maxtime = 1w
# systemd journal як джерело логів
backend = systemd
# IP, які ніколи не блокувати. Додавайте management-CIDR усвідомлено:
# широкі приватні діапазони фактично вимикають fail2ban для LAN/VPN.
ignoreip = 127.0.0.1/8 ::1
# Блокування через nftables (власна таблиця f2b)
banaction = nftables-multiport
EOF

    # Перевірка конфігурації до запуску служби
    # Відкат drop-in: повертає попередню версію або видаляє файл.
    rollback_jail() {
        if [[ -n "$previous_jail" && -f "$previous_jail" ]]; then
            mv -f -- "$previous_jail" "$JAIL_DROPIN"
        else
            rm -f -- "$JAIL_DROPIN"
        fi
    }

    if ! fail2ban-client -t >/dev/null 2>&1; then
        rollback_jail
        log_error "fail2ban не приймає конфігурацію (можлива причина — інший jail.local/jail.d) — drop-in відкочено"
    fi

    if ! systemctl enable fail2ban >/dev/null 2>&1; then
        rollback_jail
        log_error "Не вдалося увімкнути fail2ban.service — drop-in відкочено"
    fi
    # restart (а не enable --now): для вже активного юніта потрібне перезавантаження конфігу
    if ! systemctl restart fail2ban || ! wait_for_unit fail2ban; then
        log_error "Firewall застосовано, але fail2ban не запустився — перевірте: journalctl -u fail2ban"
    fi

    log_success "Fail2ban налаштовано"
    fail2ban-client status || log_warning "fail2ban-client status повернув помилку"
    fail2ban-client status sshd >/dev/null 2>&1 || log_warning "jail sshd не активний"

    # Перевірка ефективних портів: jail.local або інші jail.d можуть перекрити drop-in
    local effective eff_ports ours
    effective=$(fail2ban-client get sshd port 2>/dev/null || true)
    if [[ -n "$effective" ]]; then
        eff_ports=$(grep -oE '[0-9]+' <<< "$effective" | sort -nu | paste -sd, -)
        ours=$(printf '%s\n' "${PORTS[@]}" | sort -nu | paste -sd, -)
        if [[ "$eff_ports" != "$ours" ]]; then
            log_warning "Ефективний port jail sshd ($eff_ports) != ${ours}: перевірте jail.local та інші jail.d"
        fi
    else
        log_warning "Не вдалося прочитати ефективний port jail sshd (fail2ban-client get sshd port)"
    fi
}

# ============================================================
# Питання про Fail2ban, якщо не задано через CLI
# ============================================================
ask_fail2ban() {
    if [[ -n "$WITH_F2B" ]]; then
        return 0
    fi
    if [[ "$ASSUME_YES" == "yes" ]]; then
        WITH_F2B="yes"
        return 0
    fi
    if [[ ! -t 0 ]]; then
        log_warning "Немає інтерактивного терміналу — Fail2ban пропущено (--no-fail2ban)"
        WITH_F2B="no"
        return 0
    fi
    local ans=""
    read -r -p "Встановити Fail2ban (блокування брутфорсу SSH)? [Y/n] " ans || ans=""
    case "$ans" in
        [nN]*) WITH_F2B="no" ;;
        *)     WITH_F2B="yes" ;;
    esac
}

# ---------- Точка входу ----------
main() {
    parse_args "$@"

    [[ $EUID -eq 0 ]] || log_error "Цей скрипт потрібно запускати від root"

    # Заборона паралельних запусків (щоб не перезаписати/відкотити чужий стан)
    if command -v flock >/dev/null 2>&1; then
        exec 9>/run/install_nftables_v2.lock || log_error "Не вдалося створити lock-файл"
        flock -n 9 || log_error "Інший екземпляр скрипта вже виконується"
    fi

    if ! { [[ -f /etc/os-release ]] && grep -qi '^ID=arch' /etc/os-release; }; then
        log_warning "Виглядає не як Arch Linux — pacman може бути недоступним"
    fi
    command -v pacman >/dev/null 2>&1 || log_error "pacman не знайдений"

    detect_ports
    log_info "SSH-порт(и): ${PORTS[*]}"
    confirm_ports

    ask_fail2ban
    if [[ "$WITH_F2B" == "yes" ]]; then
        log_info "Fail2ban: УВІМКНЕНО"
    else
        log_info "Fail2ban: вимкнено (конфігурація не змінюється)"
        if systemctl is-active --quiet fail2ban 2>/dev/null; then
            log_warning "fail2ban уже активний: restart nftables перезапустить його з поточним конфігом"
        fi
    fi

    # forward policy drop ламає контейнери/VM/VPN — потрібне усвідомлене підтвердження
    if ! warn_forward_consumers; then
        if [[ "$FORCE" == "yes" ]]; then
            log_warning "Активні споживачі forward: продовжую з --force"
        elif [[ -t 0 ]]; then
            local ans=""
            read -r -p "Продовжити з forward policy drop? [y/N] " ans || ans=""
            [[ "$ans" =~ ^[Yy]$ ]] || log_error "Скасовано користувачем"
        else
            log_error "Активні docker/libvirt/podman/tailscaled: потрібен --force або інтерактивне підтвердження"
        fi
    fi

    setup_nftables
    if [[ "$WITH_F2B" == "yes" ]]; then
        setup_fail2ban
    fi

    log_success "Готово. Firewall застосовано; Fail2ban: ${WITH_F2B}"
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi

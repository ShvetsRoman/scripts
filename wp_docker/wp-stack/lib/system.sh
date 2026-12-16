#!/usr/bin/env bash
# Застосовуємо системні задачі лише після явного вибору користувача.

# Виконуємо привілейовану операцію, якщо скрипт запущено від звичайного користувача.
run_privileged() {
    if [[ "$(id -u)" -eq 0 ]]; then
        "$@"
    else
        command -v sudo >/dev/null 2>&1 || die "Для системних задач потрібен sudo; використайте --enable-cron або --enable-fail2ban після встановлення sudo"
        sudo "$@"
    fi
}

# Власник файлов інсталяції: звичайний користувач під sudo, інакше поточний.
site_owner() {
    if [[ "$(id -u)" -eq 0 && -n "${SUDO_USER:-}" ]]; then
        printf '%s' "$SUDO_USER"
    else
        printf '%s' "$(id -un)"
    fi
}

# Створює /etc/cron.d-задачу: щоденний backup і ротацію журналів Nginx.
# Задача виконується від власника каталогу, а не від root, щоб файли не змінювали власника.
install_cron_tasks() {
    local owner cron_file cron_temp
    owner="$(site_owner)"
    cron_file="/etc/cron.d/wordpress-stack-${PROJECT_NAME}"
    [[ -d /etc/cron.d ]] || die "Не знайдено /etc/cron.d; встановіть системний cron"
    cron_temp="$(mktemp /tmp/wordpress-stack-cron.XXXXXX)"
    trap 'rm -f -- "$cron_temp"' RETURN
    # 05:00 — резервна копія, 05:35 — ротація журналів; час рознесено, щоб не перекривалися.
    cat > "$cron_temp" <<EOF
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
0 5 * * * ${owner} cd "${INSTALL_DIR}" && bash ./scripts/backup.sh >> ./backups/backup.cron.log 2>&1
35 5 * * * ${owner} cd "${INSTALL_DIR}" && bash ./scripts/logrotate-nginx.sh >> ./logs/logrotate.cron.log 2>&1
EOF
    chmod 0644 "$cron_temp"
    run_privileged install -m 0644 -o root -g root "$cron_temp" "$cron_file"
    trap - RETURN
}

# Встановлює filter/jail для Fail2ban і перевіряє конфігурацію через fail2ban-client -t.
# Якщо перевірка не пройшла, служба не перезапускається — це захищає наявні правила.
install_fail2ban_config() {
    command -v systemctl >/dev/null 2>&1 || die "Автоматичне налаштування Fail2ban підтримується лише через systemd"
    command -v fail2ban-client >/dev/null 2>&1 || die "Встановіть Fail2ban окремо перед --enable-fail2ban"
    [[ -d /etc/fail2ban/filter.d && -d /etc/fail2ban/jail.d ]] || die "Не знайдено каталоги конфігурації Fail2ban"
    local filter_file="/etc/fail2ban/filter.d/wordpress-stack-${PROJECT_NAME}.conf"
    local jail_file="/etc/fail2ban/jail.d/wordpress-stack-${PROJECT_NAME}.conf"
    local jail_temp
    [[ -f "$ROOT/templates/base/fail2ban/filter.conf" ]] || die "Не знайдено шаблон фільтра Fail2ban"
    jail_temp="$(mktemp /tmp/wordpress-fail2ban-jail.XXXXXX)"
    trap 'rm -f -- "$jail_temp"' RETURN
    # [sshd] — базова перевірка SSH; [wordpress-*] читає Nginx access.log через polling.
    cat > "$jail_temp" <<EOF
[sshd]
enabled = true
port = ${SSH_PORT}
[wordpress-${PROJECT_NAME}]
enabled = true
filter = wordpress-stack-${PROJECT_NAME}
backend = polling
logpath = ${INSTALL_DIR}/logs/nginx/access.log
maxretry = 5
findtime = 10m
bantime = 1h
EOF
    run_privileged install -m 0644 -o root -g root "$ROOT/templates/base/fail2ban/filter.conf" "$filter_file"
    run_privileged install -m 0644 -o root -g root "$jail_temp" "$jail_file"
    trap - RETURN
    rm -f -- "$jail_temp"
    run_privileged fail2ban-client -t || die "Fail2ban відхилив конфігурацію; службу не перезапустили"
    run_privileged systemctl enable --now fail2ban
    run_privileged fail2ban-client reload
}

# Виконує лише явно увімкнені системні інтеграції; за замовчуванням нічого не змінює.
apply_host_integrations() {
    if [[ "$ENABLE_CRON" == true ]]; then install_cron_tasks; fi
    if [[ "$ENABLE_FAIL2BAN" == true ]]; then install_fail2ban_config; fi
}

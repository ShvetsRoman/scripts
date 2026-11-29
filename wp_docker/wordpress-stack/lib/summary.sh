#!/usr/bin/env bash
# Виводимо короткий підсумок після генерації або запуску сайта.

show_summary() {
    if [[ "$NO_START" == true ]]; then
        log INFO "Файли створено в $INSTALL_DIR; контейнери не запускалися"
        return 0
    fi
    log INFO "Версія інсталятора ${VERSION}"
    if [[ "$INIT_PROXY" == true ]]; then
        log INFO "Центральний Traefik запущено в $INSTALL_DIR"
        return 0
    fi
    log INFO "Стек запущено: $(site_url)"
    log INFO "Користувач WordPress: ${ADMIN_USER}; пароль збережений у ${INSTALL_DIR}/.env"
}

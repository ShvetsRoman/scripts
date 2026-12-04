#!/usr/bin/env bash
# Виводимо короткий підсумок після генерації або запуску сайта.

# Друкує фактично обрані режим, варіант, домен і TLS.
# Це допомагає зрозуміти, що саме буде створено, особливо перед --no-start.
show_resolved_configuration() {
    if [[ "$INIT_PROXY" == true ]]; then
        log INFO "Центральний Traefik: мережа $PROXY_NETWORK, підмережа $PROXY_SUBNET"
        return 0
    fi
    log INFO "Режим: $MODE; варіант: $DEPLOY_VARIANT; домен: $DOMAIN"
    case "$DEPLOY_VARIANT" in
        lan) log INFO "TLS: не використовується; Nginx публікує HTTP-порт на хості" ;;
        internet-own-traefik) log INFO "TLS: власний Traefik сайту (мережа ${PROJECT_NAME}_frontend)" ;;
        internet-central-proxy) log INFO "TLS: центральний Traefik (мережа $PROXY_NETWORK)" ;;
    esac
    log INFO "HSTS: $ENABLE_HSTS; secure cookie: $SECURE_COOKIE"
}

# Показує підсумок для сайта або central proxy після генерації/запуску.
show_summary() {
    show_resolved_configuration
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

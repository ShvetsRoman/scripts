#!/usr/bin/env bash
# Формуємо окрему конфігурацію центрального Traefik.

# Готує окремий каталог центрального Traefik.
# Він не може збігатися з каталогом сайта: у proxy немає .env сайта й бази даних.
prepare_proxy_directory() {
    [[ "$PROJECT_DIR_EXPLICIT" == true ]] || die "Для central proxy вкажіть окрему директорію через --dir, наприклад ~/wp-proxy"
    [[ ! -f "$INSTALL_DIR/.env" ]] || die "Каталог central proxy вже містить .env сайта; використайте іншу директорію"
    if [[ -f "$INSTALL_DIR/.env.proxy" && "$FORCE" != true ]]; then
        die "У каталозі вже є central proxy; для його оновлення передайте --force"
    fi
    mkdir -p "$INSTALL_DIR" "$INSTALL_DIR/config/traefik" "$INSTALL_DIR/letsencrypt"
    chmod 0750 "$INSTALL_DIR"
    chmod 0700 "$INSTALL_DIR/letsencrypt"
    # acme.json має існувати до старту Traefik і бути приватним: там сертифікати й ключі.
    if [[ ! -f "$INSTALL_DIR/letsencrypt/acme.json" ]]; then
        install -m 0600 /dev/null "$INSTALL_DIR/letsencrypt/acme.json"
    else
        chmod 0600 "$INSTALL_DIR/letsencrypt/acme.json"
    fi
}

# Генерує compose.proxy.yml, .env.proxy, статичний конфіг Traefik і файли керування.
# Секрети й acme.json не потрапляють у Git завдяки .gitignore.
write_proxy_files() {
    write_traefik_static_config "$INSTALL_DIR/config/traefik/traefik.yml" "$PROXY_NETWORK"
    render_template "$ROOT/templates/proxy/compose.proxy.yml" "$INSTALL_DIR/compose.proxy.yml"
    cat > "$INSTALL_DIR/.env.proxy" <<EOF
# Параметри центрального Traefik і його Docker-мережі.
COMPOSE_PROJECT_NAME=wp-proxy
TRAEFIK_IMAGE=${TRAEFIK_IMAGE}
PROXY_NETWORK=${PROXY_NETWORK}
PROXY_SUBNET=${PROXY_SUBNET}
TRAEFIK_MEMORY_LIMIT=${TRAEFIK_MEMORY_LIMIT}
PIDS_LIMIT=${PIDS_LIMIT}
ACME_EMAIL=$(dotenv_value "$EMAIL")
ACME_STAGING=${ACME_STAGING}
EOF
    chmod 0600 "$INSTALL_DIR/.env.proxy"
    chmod 0644 "$INSTALL_DIR/compose.proxy.yml" "$INSTALL_DIR/config/traefik/traefik.yml"
    install -m 0644 "$ROOT/templates/proxy/Makefile" "$INSTALL_DIR/Makefile"
    install -m 0644 "$ROOT/templates/proxy/README.md" "$INSTALL_DIR/README.md"
    cat > "$INSTALL_DIR/.gitignore" <<'EOF'
.env.proxy
letsencrypt/
EOF
}

# Скорочений виклик для main: записати всі файли proxy без запуску.
write_proxy_installation() { write_proxy_files; }

# Запускає центральний Traefik і повідомляє, де він працює.
start_proxy() {
    compose_up_wait_proxy "$INSTALL_DIR"
    log INFO "Центральний Traefik запущено в $INSTALL_DIR"
}

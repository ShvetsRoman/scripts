#!/usr/bin/env bash
# Формуємо конфігурацію сайта, його файли керування та запуск WordPress.

write_site_env() {
    local update_password=false
    [[ -z "$WP_PASSWORD_OVERRIDE" ]] || update_password=true
    umask 077
    cat > "$INSTALL_DIR/.env" <<EOF
COMPOSE_PROJECT_NAME=${PROJECT_NAME}
COMPOSE_PROFILES=${COMPOSE_PROFILES}
DEPLOY_MODE=${MODE}
SITE_DOMAIN=${DOMAIN}
SITE_URL=$(site_url)
SITE_TITLE=$(dotenv_value "$SITE_TITLE")
ADMIN_USER=${ADMIN_USER}
ADMIN_EMAIL=$(dotenv_value "$ADMIN_EMAIL")
WORDPRESS_IMAGE=${WORDPRESS_IMAGE}
WPCLI_IMAGE=${WPCLI_IMAGE}
NGINX_IMAGE=${NGINX_IMAGE}
MYSQL_IMAGE=${MYSQL_IMAGE}
TRAEFIK_IMAGE=${TRAEFIK_IMAGE}
REDIS_IMAGE=${REDIS_IMAGE}
MYSQL_DATABASE=${MYSQL_DATABASE}
MYSQL_USER=${MYSQL_USER}
MYSQL_PASSWORD=${MYSQL_PASSWORD}
MYSQL_ROOT_PASSWORD=${MYSQL_ROOT_PASSWORD}
WP_ADMIN_PASSWORD=$(dotenv_value "$WP_ADMIN_PASSWORD")
REDIS_PASSWORD=${REDIS_PASSWORD}
WORDPRESS_DB_HOST=db
WORDPRESS_REDIS_HOST=${WORDPRESS_REDIS_HOST}
WORDPRESS_REDIS_PASSWORD=${REDIS_PASSWORD}
ENABLE_REDIS=${ENABLE_REDIS}
ENABLE_HSTS=${ENABLE_HSTS}
ENABLE_TRAEFIK=${ENABLE_TRAEFIK}
NO_TRAEFIK=${NO_TRAEFIK}
ACME_EMAIL=${EMAIL}
ACME_STAGING=${ACME_STAGING}
PHP_MEMORY_LIMIT=${PHP_MEMORY_LIMIT}
UPLOAD_LIMIT=${UPLOAD_LIMIT}
POST_MAX_SIZE=${POST_MAX_SIZE}
MAX_EXECUTION_TIME=${MAX_EXECUTION_TIME}
MAX_INPUT_VARS=${MAX_INPUT_VARS}
DB_MEMORY_LIMIT=${DB_MEMORY_LIMIT}
WP_MEMORY_LIMIT=${WP_MEMORY_LIMIT}
WPCLI_MEMORY_LIMIT=${WPCLI_MEMORY_LIMIT}
NGINX_MEMORY_LIMIT=${NGINX_MEMORY_LIMIT}
TRAEFIK_MEMORY_LIMIT=${TRAEFIK_MEMORY_LIMIT}
REDIS_MEMORY_LIMIT=${REDIS_MEMORY_LIMIT}
REDIS_MAXMEMORY=${REDIS_MAXMEMORY}
PIDS_LIMIT=${PIDS_LIMIT}
DB_PIDS_LIMIT=${DB_PIDS_LIMIT}
FRONTEND_SUBNET=${FRONTEND_SUBNET}
PROXY_NETWORK=${PROXY_NETWORK}
PROXY_SUBNET=${PROXY_SUBNET}
SECURE_COOKIE=${SECURE_COOKIE}
WORDPRESS_LANG_INSTALL=${WORDPRESS_LANG_INSTALL}
WORDPRESS_THEMES_INSTALL=${WORDPRESS_THEMES_INSTALL}
WORDPRESS_THEMES_ACTIVATE=${WORDPRESS_THEMES_ACTIVATE}
WORDPRESS_PLUGINS_INSTALL=${WORDPRESS_PLUGINS_INSTALL}
INSTALL_FORCE=${FORCE}
INSTALL_UPDATE_ADMIN_PASSWORD=${update_password}
NGINX_HOST_PORT=${NGINX_HOST_PORT}
BACKUP_RETENTION_DAYS=${BACKUP_RETENTION_DAYS}
BACKUP_INCLUDE_FILES=${BACKUP_INCLUDE_FILES}
EOF
    chmod 0600 "$INSTALL_DIR/.env"
}

render_site_files() {
    local hsts_header="" trusted
    if [[ "$MODE" == internet && "$ENABLE_HSTS" == true ]]; then
        hsts_header='add_header Strict-Transport-Security "max-age=31536000" always;'
    fi
    trusted="# Заголовки forwarded ігноруються, оскільки довіреного проксі немає."
    if [[ "$MODE" == internet ]]; then
        trusted="set_real_ip_from ${FRONTEND_SUBNET};"
        if [[ "$NO_TRAEFIK" == true ]]; then trusted+=$'\nset_real_ip_from '"${PROXY_SUBNET};"; fi
        trusted+=$'\nreal_ip_header X-Forwarded-For;\nreal_ip_recursive on;'
    fi

    render_template() {
        local source_file="$1" target_file="$2"
        sed \
            -e "s|\${UPLOAD_LIMIT}|${UPLOAD_LIMIT}|g" \
            -e "s|\${POST_MAX_SIZE}|${POST_MAX_SIZE}|g" \
            -e "s|\${PHP_MEMORY_LIMIT}|${PHP_MEMORY_LIMIT}|g" \
            -e "s|\${MAX_EXECUTION_TIME}|${MAX_EXECUTION_TIME}|g" \
            -e "s|\${MAX_INPUT_VARS}|${MAX_INPUT_VARS}|g" \
            -e "s|\${SECURE_COOKIE}|${SECURE_COOKIE}|g" \
            -e "s|\${HSTS_HEADER}|__HSTS_HEADER__|g" \
            -e "s|\${FRONTEND_SUBNET}|${FRONTEND_SUBNET}|g" \
            -e "s|\${REAL_IP_TRUSTED}|__REAL_IP_TRUSTED__|g" \
            "$source_file" > "$target_file"
        if [[ "$source_file" == */security-headers.conf ]]; then
            if [[ -n "$hsts_header" ]]; then printf '%s\n' "$hsts_header" >> "$target_file"; fi
            sed -i '/__HSTS_HEADER__/d' "$target_file"
        elif [[ "$source_file" == */real-ip.conf ]]; then
            printf '%s\n' "$trusted" >> "$target_file"
            sed -i '/__REAL_IP_TRUSTED__/d' "$target_file"
        fi
    }

    render_template "$ROOT/templates/compose.yml" "$INSTALL_DIR/compose.yml"
    render_template "$ROOT/templates/nginx/default.conf" "$INSTALL_DIR/config/nginx/default.conf"
    render_template "$ROOT/templates/nginx/security-headers.conf" "$INSTALL_DIR/config/nginx/security-headers.conf"
    render_template "$ROOT/templates/nginx/real-ip.conf" "$INSTALL_DIR/config/nginx/real-ip.conf"
    render_template "$ROOT/templates/php/custom.ini" "$INSTALL_DIR/config/php/custom.ini"
    install -m 0644 "$ROOT/templates/php/fpm-ping.conf" "$INSTALL_DIR/config/php/fpm-ping.conf"
    install -m 0644 "$ROOT/templates/README-site.md" "$INSTALL_DIR/README.md"
    install -m 0644 "$ROOT/templates/Makefile" "$INSTALL_DIR/Makefile"
    install -m 0755 "$ROOT/templates/scripts/backup.sh" "$INSTALL_DIR/scripts/backup.sh"
    install -m 0755 "$ROOT/templates/scripts/restore.sh" "$INSTALL_DIR/scripts/restore.sh"
    install -m 0755 "$ROOT/templates/scripts/healthcheck.sh" "$INSTALL_DIR/scripts/healthcheck.sh"
    install -m 0755 "$ROOT/templates/scripts/logrotate-nginx.sh" "$INSTALL_DIR/scripts/logrotate-nginx.sh"
    install -m 0755 "$ROOT/templates/scripts/wp-install.sh" "$INSTALL_DIR/scripts/wp-install.sh"
}

write_site_compose_override() {
    if [[ "$MODE" != internet ]]; then
        cat > "$INSTALL_DIR/compose.override.yml" <<EOF
services:
  nginx:
    ports:
      - "${NGINX_HOST_PORT}:80"
EOF
    elif [[ "$NO_TRAEFIK" == true ]]; then
        cat > "$INSTALL_DIR/compose.override.yml" <<EOF
services:
  nginx:
    ports: []
    networks: [frontend, backend, proxy]
    labels:
      traefik.enable: "true"
      traefik.docker.network: "${PROXY_NETWORK}"
      traefik.http.routers.${PROJECT_NAME}.rule: "Host(\`${DOMAIN}\`)"
      traefik.http.routers.${PROJECT_NAME}.entrypoints: websecure
      traefik.http.routers.${PROJECT_NAME}.tls.certresolver: letsencrypt
      traefik.http.routers.${PROJECT_NAME}.tls.domains[0].main: "${DOMAIN}"
      traefik.http.services.${PROJECT_NAME}.loadbalancer.server.port: "80"
networks:
  proxy:
    external: true
    name: "${PROXY_NETWORK}"
EOF
    else
        cat > "$INSTALL_DIR/compose.override.yml" <<EOF
services:
  traefik:
    ports: ["80:80", "443:443"]
    command:
      - --configFile=/etc/traefik/traefik.yml
      - --providers.docker=true
      - --providers.docker.exposedbydefault=false
      - --providers.docker.network=\${PROXY_NETWORK}
      - --entrypoints.web.address=:80
      - --entrypoints.websecure.address=:443
      - --entrypoints.web.http.redirections.entrypoint.to=websecure
      - --certificatesresolvers.letsencrypt.acme.email=${EMAIL}
$(if [[ "$ACME_STAGING" == true ]]; then printf '%s\n' '      - --certificatesresolvers.letsencrypt.acme.caserver=https://acme-staging-v02.api.letsencrypt.org/directory'; fi)
      - --certificatesresolvers.letsencrypt.acme.storage=/letsencrypt/acme.json
      - --certificatesresolvers.letsencrypt.acme.httpchallenge=true
      - --certificatesresolvers.letsencrypt.acme.httpchallenge.entrypoint=web
  nginx:
    ports: []
    labels:
      traefik.enable: "true"
      traefik.http.routers.${PROJECT_NAME}.rule: "Host(\`${DOMAIN}\`)"
      traefik.http.routers.${PROJECT_NAME}.entrypoints: websecure
      traefik.http.routers.${PROJECT_NAME}.tls.certresolver: letsencrypt
      traefik.http.routers.${PROJECT_NAME}.tls.domains[0].main: "${DOMAIN}"
      traefik.http.services.${PROJECT_NAME}.loadbalancer.server.port: "80"
EOF
    fi
}

write_site_files() {
    write_site_env
    render_site_files
    if [[ "$MODE" == internet && "$NO_TRAEFIK" != true ]]; then
        write_traefik_static_config "$INSTALL_DIR/config/traefik/traefik.yml" "${PROJECT_NAME}_frontend"
    fi
    write_site_compose_override
    cat > "$INSTALL_DIR/.gitignore" <<'EOF'
.env
.env.proxy
data/
backups/
logs/
letsencrypt/
EOF
    if [[ -f "$INSTALL_DIR/config/traefik/traefik.yml" ]]; then
        chmod 0644 "$INSTALL_DIR/compose.yml" "$INSTALL_DIR/compose.override.yml" \
            "$INSTALL_DIR/config/nginx/default.conf" "$INSTALL_DIR/config/nginx/security-headers.conf" \
            "$INSTALL_DIR/config/nginx/real-ip.conf" "$INSTALL_DIR/config/php/custom.ini" \
            "$INSTALL_DIR/config/php/fpm-ping.conf" "$INSTALL_DIR/config/traefik/traefik.yml"
    else
        chmod 0644 "$INSTALL_DIR/compose.yml" "$INSTALL_DIR/compose.override.yml" \
            "$INSTALL_DIR/config/nginx/default.conf" "$INSTALL_DIR/config/nginx/security-headers.conf" \
            "$INSTALL_DIR/config/nginx/real-ip.conf" "$INSTALL_DIR/config/php/custom.ini" \
            "$INSTALL_DIR/config/php/fpm-ping.conf"
    fi
    fix_site_ownership
}

start_site() {
    check_nginx_config
    compose_up_wait "$INSTALL_DIR"
    (cd "$INSTALL_DIR" && docker compose --profile tools run --rm --no-deps wpcli bash /scripts/wp-install.sh)
}

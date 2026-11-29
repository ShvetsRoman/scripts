#!/usr/bin/env bash
# Формуємо окрему конфігурацію центрального Traefik.

prepare_proxy_directory() {
    [[ "$PROJECT_DIR_EXPLICIT" == true ]] || die "Для central proxy вкажіть окрему директорію через --dir, наприклад ~/wp-proxy"
    [[ ! -f "$INSTALL_DIR/.env" ]] || die "Каталог central proxy вже містить .env сайта; використайте іншу директорію"
    if [[ -f "$INSTALL_DIR/.env.proxy" && "$FORCE" != true ]]; then
        die "У каталозі вже є central proxy; для його оновлення передайте --force"
    fi
    mkdir -p "$INSTALL_DIR" "$INSTALL_DIR/config/traefik" "$INSTALL_DIR/letsencrypt"
    chmod 0750 "$INSTALL_DIR"
    chmod 0700 "$INSTALL_DIR/letsencrypt"
    if [[ ! -f "$INSTALL_DIR/letsencrypt/acme.json" ]]; then
        install -m 0600 /dev/null "$INSTALL_DIR/letsencrypt/acme.json"
    else
        chmod 0600 "$INSTALL_DIR/letsencrypt/acme.json"
    fi
}

write_proxy_files() {
    write_traefik_static_config "$INSTALL_DIR/config/traefik/traefik.yml" "$PROXY_NETWORK"
    cat > "$INSTALL_DIR/compose.proxy.yml" <<'EOF'
services:
  # Єдиний Traefik обслуговує кілька Internet-сайтів.
  traefik:
    image: "${TRAEFIK_IMAGE}"
    restart: unless-stopped
    security_opt: [no-new-privileges:true]
    ports: ["80:80", "443:443"]
    healthcheck:
      test: ["CMD", "traefik", "healthcheck", "--ping"]
      interval: 30s
      timeout: 5s
      retries: 5
      start_period: 10s
    mem_limit: "${TRAEFIK_MEMORY_LIMIT}"
    pids_limit: "${PIDS_LIMIT}"
    logging:
      driver: json-file
      options: {max-size: "10m", max-file: "3"}
    command: ["--configFile=/etc/traefik/traefik.yml"]
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock:ro
      - ./config/traefik/traefik.yml:/etc/traefik/traefik.yml:ro
      - ./letsencrypt:/letsencrypt
    networks: [proxy]
networks:
  # Спільна мережа сайтів, які під'єднуються через --no-traefik.
  proxy:
    name: "${PROXY_NETWORK}"
    driver: bridge
    ipam:
      config:
        - subnet: "${PROXY_SUBNET}"
EOF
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
    cat > "$INSTALL_DIR/Makefile" <<'EOF'
# Керування центральним Traefik (спільний proxy для кількох сайтів).
SHELL := /bin/bash
COMPOSE := docker compose --env-file .env.proxy -f compose.proxy.yml

.PHONY: help config up down restart status logs healthcheck pull

help: ## Показати доступні команди
	@awk 'BEGIN {FS = ":.*## "; print "Команди:"} /^[a-zA-Z0-9_-]+:.*## / {printf "  %-16s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

config: ## Перевірити конфігурацію Compose
	$(COMPOSE) config --quiet

up: ## Запустити proxy
	$(COMPOSE) up -d --remove-orphans --wait --wait-timeout 180

down: ## Зупинити proxy (сайти стануть недоступними)
	$(COMPOSE) down

restart: ## Перезапустити proxy без зупинки сайтів
	$(COMPOSE) restart

status: ## Показати стан proxy
	$(COMPOSE) ps

logs: ## Переглядати логи Traefik
	$(COMPOSE) logs -f --tail=100 traefik

healthcheck: ## Перевірити Traefik ping
	$(COMPOSE) exec traefik traefik healthcheck --ping

pull: ## Завантажити новий образ Traefik
	$(COMPOSE) pull
EOF
    cat > "$INSTALL_DIR/README.md" <<'EOF'
# Центральний Traefik

Один proxy обслуговує всі Internet-сайти, підключені через `--no-traefik`.

```bash
make status
make logs
make restart
make healthcheck
```

- `make down` зупиняє proxy, тому всі сайти стають недоступними; для оновлення краще
  використовувати `make pull && make up` або `make restart`.
- `letsencrypt/acme.json` містить сертифікати; зберігайте його приватним і не видаляйте
  без потреби. Для переходу зі staging на production створіть окреме сховище.
- `.env.proxy` містить параметри proxy; не передавайте його іншим.
EOF
    chmod 0644 "$INSTALL_DIR/Makefile" "$INSTALL_DIR/README.md"
    cat > "$INSTALL_DIR/.gitignore" <<'EOF'
.env.proxy
letsencrypt/
EOF
}

write_proxy_installation() { write_proxy_files; }

start_proxy() {
    compose_up_wait_proxy "$INSTALL_DIR"
    log INFO "Центральний Traefik запущено в $INSTALL_DIR"
}

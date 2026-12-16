# Набір коротких команд для керування окремою інсталяцією WordPress.
# Кожна ціль із ## з’являється в make help; дані й контейнери не видаляються без явної команди.
SHELL := /bin/bash
COMPOSE := docker compose
TOOLS := docker compose --profile tools

.PHONY: help config up down restart status logs logs-nginx logs-wordpress logs-db logs-redis \
        shell wp install backup restore healthcheck pull update clean

help: ## Показати доступні команди
	@awk 'BEGIN {FS = ":.*## "; print "Команди:"} /^[a-zA-Z0-9_-]+:.*## / {printf "  %-16s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

config: ## Перевірити злиту конфігурацію Compose
	$(COMPOSE) config --quiet

up: ## Запустити сервіси й дочекатися готовності healthcheck
	$(COMPOSE) up -d --remove-orphans --wait --wait-timeout 180

down: ## Зупинити сервіси, не видаляючи дані
	$(COMPOSE) down

restart: ## Перезапустити сервіси
	$(COMPOSE) restart

status: ## Показати стан контейнерів
	$(COMPOSE) ps

logs: ## Переглядати останні логи всіх сервісів
	$(COMPOSE) logs -f --tail=100

logs-nginx: ## Переглядати логи Nginx
	$(COMPOSE) logs -f --tail=100 nginx

logs-wordpress: ## Переглядати логи PHP-FPM
	$(COMPOSE) logs -f --tail=100 wordpress

logs-db: ## Переглядати логи бази даних
	$(COMPOSE) logs -f --tail=100 db

logs-redis: ## Переглядати логи Redis (лише з --enable-redis)
	$(COMPOSE) logs -f --tail=100 redis

shell: ## Відкрити оболонку PHP-контейнера
	$(COMPOSE) exec wordpress sh

wp: ## Запустити команду WP-CLI, наприклад make wp CMD="plugin list"
	@test -n "$(CMD)" || (echo 'Вкажіть команду: make wp CMD="plugin list"' >&2; exit 2)
	$(TOOLS) run --rm --no-deps wpcli wp $(CMD)

install: ## Запустити ідемпотентне налаштування WordPress
	$(COMPOSE) up -d --wait --wait-timeout 180
	$(TOOLS) run --rm --no-deps wpcli bash /scripts/wp-install.sh

backup: ## Створити резервну копію БД (і файлів, якщо BACKUP_INCLUDE_FILES=true)
	@bash ./scripts/backup.sh

restore: ## Відновити з backups/ (BACKUP=назва.sql.gz або назва-full-....tar.gz)
	@test -n "$(BACKUP)" || (echo 'Вкажіть BACKUP=назва-файлу' >&2; exit 2)
	@bash ./scripts/restore.sh "$(BACKUP)"

healthcheck: ## Перевірити стан контейнерів і HTTP-відповідь сайту
	@bash ./scripts/healthcheck.sh

pull: ## Завантажити образи сервісів
	$(COMPOSE) pull

update: backup pull ## Зробити backup, завантажити образи й оновити сервіси
	$(COMPOSE) up -d --remove-orphans --wait --wait-timeout 180

clean: ## Зупинити сервіси й прибрати непотрібні контейнери без видалення даних
	$(COMPOSE) down --remove-orphans
